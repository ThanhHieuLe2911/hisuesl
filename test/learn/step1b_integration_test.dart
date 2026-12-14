import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisuesl/features/auth/services/otp_service.dart';
import 'package:hisuesl/features/chatbot/services/user_data_service.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/features/learn/services/quiz_service.dart';

void main() {
  late HttpServer server;
  String? capturedAuthHeader;
  Map<String, dynamic>? capturedChatBody;
  Map<String, dynamic>? capturedSyncBody;
  late Completer<Map<String, dynamic>> syncCompleter;

  setUp(() async {
    capturedAuthHeader = null;
    capturedChatBody = null;
    capturedSyncBody = null;
    syncCompleter = Completer<Map<String, dynamic>>();
    ApiService.tokenProviderOverride = () async => 'mock-firebase-id-token';

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=http://127.0.0.1:${server.port}/hisuesl_backend/api/',
    );

    server.listen((request) async {
      capturedAuthHeader = request.headers.value(HttpHeaders.authorizationHeader);
      final raw = await utf8.decoder.bind(request).join();
      final body = raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw) as Map<String, dynamic>;

      if (request.uri.path.endsWith('/api/otp/send')) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'success': true,
          'resend_cooldown': 60,
          'message': 'Đã gửi OTP!',
        }));
      } else if (request.uri.path.endsWith('/api/otp/verify')) {
        request.response.headers.contentType = ContentType.json;
        if (body['otp'] == '123456') {
          request.response.write(jsonEncode({'verified': true, 'message': 'OK'}));
        } else {
          request.response.statusCode = 400;
          request.response.write(jsonEncode({'error': 'Mã OTP sai'}));
        }
      } else if (request.uri.path.endsWith('/api/quiz/check')) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'question_id': body['question_id'],
          'is_correct': body['answer'] == 'Xin chào',
          'correct_answer': 'Xin chào',
          'display_answer': 'Xin chào',
          'explanation': 'Hello nghĩa là Xin chào.',
        }));
      } else if (request.uri.path.endsWith('/api/quiz/submit')) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'already_submitted': false,
          'attempt_id': body['attempt_id'],
          'unit_id': body['unit_id'],
          'cefr_level': body['cefr_level'],
          'correct_count': 8,
          'total_questions': 10,
          'accuracy': 0.8,
          'passed': true,
          'points_earned': 140,
          'max_streak': 5,
          'mistakes': [],
        }));
      } else if (request.uri.path.endsWith('/api/users/sync')) {
        capturedSyncBody = body;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'synced': true}));
      } else if (request.uri.path.endsWith('/api/chat')) {
        capturedChatBody = body;
        request.response.headers.set(HttpHeaders.contentTypeHeader, 'text/event-stream; charset=utf-8');
        if (body['message'] == 'TEST_ABRUPT_EOF') {
          // Simulate mid-stream disconnect before {"done": true}
          request.response.write('data: ${jsonEncode({'text': 'Các câu bạn từng'})}\n\n');
        } else if (body['message'] == 'TEST_TRUNCATED_NO_TRAILING_NL') {
          request.response.write('data: ${jsonEncode({'text': 'Đoạn giải thích dài...'})}\n\n');
          request.response.write('data: ${jsonEncode({'done': true, 'truncated': true, 'finish_reason': 'MAX_TOKENS'})}');
        } else {
          request.response.write('data: ${jsonEncode({'text': 'Chào bạn, '})}\n\n');
          request.response.write('data: ${jsonEncode({'text': 'từ này nghĩa là đạt được.'})}\n\n');
          request.response.write('data: ${jsonEncode({'done': true, 'model': 'gemini-3.6-flash', 'truncated': false})}\n\n');
        }
      } else {
        request.response.statusCode = 404;
        request.response.write(jsonEncode({'error': 'not found'}));
      }
      await request.response.close();
      if (request.uri.path.endsWith('/api/users/sync') &&
          !syncCompleter.isCompleted) {
        syncCompleter.complete(body);
      }
    });
  });

  tearDown(() async {
    ApiService.tokenProviderOverride = null;
    await server.close(force: true);
  });

  test('resolveMediaUrl builds backend-relative avatar URL cleanly', () {
    expect(
      ApiService.resolveMediaUrl('uploads/avatars/abc.jpg?v=123'),
      'http://127.0.0.1:${server.port}/hisuesl_backend/uploads/avatars/abc.jpg?v=123',
    );
    expect(
      ApiService.resolveMediaUrl('https://cdn.example.com/a.png'),
      'https://cdn.example.com/a.png',
    );
    expect(ApiService.resolveMediaUrl(''), isNull);
  });

  test('OtpService delegates send and verify to backend API', () async {
    final sendRes = await OtpService.sendOtp('test@hisuesl.app');
    expect(sendRes.success, isTrue);
    expect(sendRes.resendCooldown, 60);

    final badVerify = await OtpService.verifyOtp('test@hisuesl.app', '000000');
    expect(badVerify.success, isFalse);

    final okVerify = await OtpService.verifyOtp('test@hisuesl.app', '123456');
    expect(okVerify.success, isTrue);
  });

  test('QuizService checkAnswer and server-authoritative finishQuiz sync leaderboard', () async {
    final db = FakeFirebaseFirestore();
    final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u1'), signedIn: true);
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await db.collection('users').doc('u1').set({
      'uid': 'u1',
      'email': 'u1@example.com',
      'name': 'Học viên A',
      'points': 50,
      'totalPoints': 50,
      'dayStreak': 1,
      'lastLearnDate': yesterday,
      'hearts': 5,
      'level': 'A1',
    });

    final quizService =
        QuizService(firestore: db, auth: auth, syncBackend: true);
    final check = await quizService.checkAnswer('q1_A1_01', 'Xin chào');
    expect(capturedAuthHeader, 'Bearer mock-firebase-id-token');
    expect(check.isCorrect, isTrue);
    expect(check.explanation, 'Hello nghĩa là Xin chào.');

    // Even if client passes fake pointsEarned=99999, server result (140) overrides it!
    final result = await quizService.finishQuiz(
      99999,
      1,
      level: 'A1',
      correctCount: 1,
      totalQuestions: 10,
      attemptId: 'att_server_1',
      submittedAnswers: [
        {'question_id': 'q1_A1_01', 'answer': 'Xin chào'},
      ],
    );
    expect(result.pointsEarned, 140);
    expect(result.correctCount, 8);
    expect(result.passed, isTrue);

    final userDoc = (await db.collection('users').doc('u1').get()).data()!;
    expect(userDoc['points'], 190);
    expect(userDoc['totalPoints'], 190);

    // Public leaderboard synced without private email field
    final lbDoc = (await db.collection('leaderboard').doc('u1').get()).data()!;
    expect(lbDoc['totalPoints'], 190);
    expect(lbDoc['dayStreak'], 2);
    expect(lbDoc['name'], 'Học viên A');
    expect(lbDoc.containsKey('email'), isFalse);

    // Backend MySQL profile synced in background (non-blocking) with updated day_streak = 2
    final synced =
        await syncCompleter.future.timeout(const Duration(seconds: 3));
    expect(capturedSyncBody, isNotNull);
    expect(synced['day_streak'], 2);
    expect(synced['total_points'], 190);
  });

  test('ApiService.postSseStream parses SSE chunks and sends Bearer + multi-turn history', () async {
    final chunks = await ApiService.postSseStream('chat', {
      'message': 'Achieve nghĩa là gì?',
      'history': [
        {'role': 'user', 'text': 'Xin chào'},
        {'role': 'model', 'text': 'Chào bạn!'},
      ],
      'stream': true,
    }).toList();

    expect(capturedAuthHeader, 'Bearer mock-firebase-id-token');
    expect((capturedChatBody?['history'] as List).length, 2);
    expect(chunks.join(), 'Chào bạn, từ này nghĩa là đạt được.');
  });

  test('ApiService.postSseStream detects abrupt EOF without done event instead of silently truncating', () async {
    final received = <String>[];
    Object? caughtError;
    try {
      await for (final chunk in ApiService.postSseStream('chat', {
        'message': 'TEST_ABRUPT_EOF',
        'stream': true,
      })) {
        received.add(chunk);
      }
    } catch (e) {
      caughtError = e;
    }
    expect(received.join(), 'Các câu bạn từng');
    expect(caughtError, isNotNull);
    expect(caughtError.toString(), contains('ngắt'));
  });

  test('ApiService.postSseStream flushes trailing SSE event without newline and forwards truncated flag', () async {
    Map<String, dynamic>? doneMeta;
    final chunks = await ApiService.postSseStream(
      'chat',
      {'message': 'TEST_TRUNCATED_NO_TRAILING_NL', 'stream': true},
      onDoneEvent: (ev) => doneMeta = ev,
    ).toList();

    expect(chunks.join(), 'Đoạn giải thích dài...');
    expect(doneMeta?['truncated'], isTrue);
    expect(doneMeta?['finish_reason'], 'MAX_TOKENS');
  });

  test('UserData.buildSystemPrompt includes learnedUnits context', () {
    final userData = UserData(name: 'Hieu', level: 'B1', learnedUnits: [1, 4]);
    final prompt = userData.buildSystemPrompt();
    expect(prompt, contains('Chào hỏi'));
    expect(prompt, contains('Mua sắm'));
    expect(prompt, contains('B1'));
  });
}
