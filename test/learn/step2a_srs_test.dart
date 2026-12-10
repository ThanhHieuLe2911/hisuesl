import 'dart:convert';
import 'dart:io';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hisuesl/features/learn/models/question_model.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/features/speaking/services/speech_service.dart';
import 'package:hisuesl/features/srs/models/srs_item.dart';
import 'package:hisuesl/features/srs/screens/srs_review_screen.dart';
import 'package:hisuesl/features/srs/services/srs_service.dart';

class _FakeSrsSpeechRecognizer implements SpeechRecognizerAdapter {
  final String scriptedResult;
  bool _listening = false;

  _FakeSrsSpeechRecognizer(this.scriptedResult);

  @override
  bool get isListening => _listening;

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String errorMessage)? onError,
  }) async =>
      true;

  @override
  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
    String localeId = 'en_US',
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    _listening = false;
    onResult(scriptedResult, true);
  }

  @override
  Future<void> stopListening() async => _listening = false;

  @override
  Future<void> cancel() async => _listening = false;
}

class _SpeakingSrsTestService extends SrsService {
  String? submittedQuestionId;
  dynamic submittedAnswer;

  _SpeakingSrsTestService({required super.firestore, required super.auth})
      : super(syncBackend: false);

  @override
  Future<SrsQueueResponse> fetchQueue({
    int limit = 10,
    bool includeUpcoming = false,
  }) async {
    return SrsQueueResponse(
      summary: const SrsSummary(
        totalMistakes: 1,
        dueCount: 1,
        masteredCount: 0,
      ),
      items: [
        SrsItem.fromJson({
          'question_id': 'sw_v1_A1_01',
          'unit_id': 1,
          'unit_title': 'Chào hỏi',
          'cefr_level': 'B1',
          'wrong_count': 2,
          'correct_streak': 0,
          'ease_factor': 2.3,
          'interval_days': 1,
          'next_review_at': '2026-12-10 08:00:00',
          'is_due': true,
          'mastery_stage': 'learning',
          'type': 'speaking',
          'question_text': 'communicate',
          'options': null,
          'speaking': {
            'vocab_id': 'v1_A1_01',
            'target_text': 'communicate',
            'pronunciation': '/kəˈmjuːnɪkeɪt/',
            'meaning': 'giao tiếp',
            'focus_word': 'communicate',
            'is_sentence': false,
          },
        }),
      ],
    );
  }

  @override
  Future<SrsReviewResult> submitReview(
    String questionId,
    dynamic answer,
  ) async {
    submittedQuestionId = questionId;
    submittedAnswer = answer;
    return SrsReviewResult(
      questionId: questionId,
      isCorrect: true,
      displayAnswer: 'communicate',
      explanation: '"communicate" (/kəˈmjuːnɪkeɪt/) có nghĩa là "giao tiếp".',
      wrongCount: 2,
      correctStreak: 1,
      easeFactor: 2.4,
      intervalDays: 3,
      nextReviewAt: DateTime(2026, 12, 13, 8, 0),
      masteryStage: 'reviewing',
    );
  }

  @override
  Future<void> syncSrsReminderNotification(SrsSummary summary) async {}
}

class _WidgetTestSrsService extends SrsService {
  _WidgetTestSrsService({required super.firestore, required super.auth})
      : super(syncBackend: false);

  @override
  Future<SrsQueueResponse> fetchQueue({
    int limit = 10,
    bool includeUpcoming = false,
  }) async {
    return SrsQueueResponse(
      summary: const SrsSummary(
        totalMistakes: 1,
        dueCount: 1,
        masteredCount: 0,
        nextDueAt: null,
      ),
      items: [
        SrsItem(
          questionId: 'q1_B1_01',
          unitId: 1,
          unitTitle: 'Chào hỏi',
          cefrLevel: 'B1',
          wrongCount: 2,
          correctStreak: 0,
          easeFactor: 2.1,
          intervalDays: 1,
          nextReviewAt: DateTime(2026, 12, 9, 8, 0),
          isDue: true,
          masteryStage: 'learning',
          question: QuestionModel(
            id: 'q1_B1_01',
            unitId: 1,
            cefrLevel: 'B1',
            type: QuestionType.multipleChoice,
            questionText: 'Nghĩa của từ "reliable" là gì?',
            options: const ['Đáng tin cậy', 'Thất vọng'],
          ),
        ),
      ],
    );
  }

  @override
  Future<SrsReviewResult> submitReview(
    String questionId,
    dynamic answer,
  ) async {
    final isCorrect = answer == 'Đáng tin cậy';
    return SrsReviewResult(
      questionId: questionId,
      isCorrect: isCorrect,
      displayAnswer: 'Đáng tin cậy',
      explanation: '"reliable" (/rɪˈlaɪəbl/) có nghĩa là "đáng tin cậy".',
      wrongCount: isCorrect ? 2 : 3,
      correctStreak: isCorrect ? 1 : 0,
      easeFactor: isCorrect ? 2.2 : 1.9,
      intervalDays: isCorrect ? 3 : 1,
      nextReviewAt: DateTime(2026, 12, 12, 8, 0),
      masteryStage: isCorrect ? 'reviewing' : 'learning',
    );
  }

  @override
  Future<void> syncSrsReminderNotification(SrsSummary summary) async {}
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test(
      'SrsService.computeSafeReminderTime avoids late-night and early-morning hours',
      () {
    final now = DateTime(2026, 12, 9, 10, 0);

    final lateNight = SrsService.computeSafeReminderTime(
      DateTime(2026, 12, 9, 23, 30),
      now: now,
    );
    expect(lateNight, DateTime(2026, 12, 10, 8, 30));

    final earlyMorning = SrsService.computeSafeReminderTime(
      DateTime(2026, 12, 10, 3, 15),
      now: now,
    );
    expect(earlyMorning, DateTime(2026, 12, 10, 8, 30));

    final daytime = SrsService.computeSafeReminderTime(
      DateTime(2026, 12, 10, 14, 0),
      now: now,
    );
    expect(daytime, DateTime(2026, 12, 10, 14, 0));
  });

  test(
      'SrsService fetches queue, submits review, and recovers +1 heart when >=60%',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    String? capturedAuthHeader;
    ApiService.tokenProviderOverride = () async => 'mock-srs-token';
    addTearDown(() => ApiService.tokenProviderOverride = null);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    dotenv.testLoad(
      fileInput:
          'API_BASE_URL=http://127.0.0.1:${server.port}/hisuesl_backend/api/',
    );

    server.listen((request) async {
      capturedAuthHeader =
          request.headers.value(HttpHeaders.authorizationHeader);
      final raw = await utf8.decoder.bind(request).join();
      final body = raw.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;

      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/api/srs/queue')) {
        request.response.write(jsonEncode({
          'summary': {
            'total_mistakes': 1,
            'due_count': 1,
            'mastered_count': 0,
            'next_due_at': null,
          },
          'items': [
            {
              'question_id': 'q1_B1_01',
              'unit_id': 1,
              'unit_title': 'Chào hỏi',
              'cefr_level': 'B1',
              'wrong_count': 2,
              'correct_streak': 0,
              'ease_factor': 2.1,
              'interval_days': 1,
              'next_review_at': '2026-12-09 08:00:00',
              'is_due': true,
              'mastery_stage': 'learning',
              'type': 'multipleChoice',
              'question_text': 'Nghĩa của từ "reliable" là gì?',
              'options': ['Đáng tin cậy', 'Thất vọng'],
            },
          ],
        }));
      } else if (request.uri.path.endsWith('/api/srs/review')) {
        final isCorrect = body['answer'] == 'Đáng tin cậy';
        request.response.write(jsonEncode({
          'question_id': body['question_id'],
          'type': 'multipleChoice',
          'is_correct': isCorrect,
          'display_answer': 'Đáng tin cậy',
          'explanation':
              '"reliable" (/rɪˈlaɪəbl/) có nghĩa là "đáng tin cậy".',
          'srs': {
            'wrong_count': isCorrect ? 2 : 3,
            'correct_streak': isCorrect ? 1 : 0,
            'ease_factor': isCorrect ? 2.2 : 1.9,
            'interval_days': isCorrect ? 3 : 1,
            'next_review_at': '2026-12-12 08:00:00',
            'mastery_stage': isCorrect ? 'reviewing' : 'learning',
          },
        }));
      } else {
        request.response.statusCode = 404;
        request.response.write(jsonEncode({'error': 'not found'}));
      }
      await request.response.close();
    });

    final db = FakeFirebaseFirestore();
    final auth =
        MockFirebaseAuth(mockUser: MockUser(uid: 'u1'), signedIn: true);
    await db.collection('users').doc('u1').set({
      'uid': 'u1',
      'name': 'Genos Men',
      'hearts': 0,
      'points': 830,
      'totalPoints': 9160,
      'dayStreak': 2,
    });

    final srs = SrsService(firestore: db, auth: auth, syncBackend: false);
    final queue = await srs.fetchQueue(limit: 5, includeUpcoming: true);
    expect(capturedAuthHeader, 'Bearer mock-srs-token');
    expect(queue.summary.dueCount, 1);
    expect(queue.items.length, 1);
    expect(queue.items.first.question.correctAnswer, isNull);

    final rev = await srs.submitReview('q1_B1_01', 'Đáng tin cậy');
    expect(rev.isCorrect, isTrue);
    expect(rev.intervalDays, 3);
    expect(rev.correctStreak, 1);

    // Below 60% does NOT recover heart
    final failReward = await srs.completeSessionReward(
      correctCount: 0,
      totalCount: 1,
      recoverHeart: true,
    );
    expect(failReward.heartRecovered, isFalse);
    expect((await db.collection('users').doc('u1').get()).data()?['hearts'], 0);

    // >= 60% recovers +1 heart and awards +5 XP
    final passReward = await srs.completeSessionReward(
      correctCount: 1,
      totalCount: 1,
      recoverHeart: true,
    );
    expect(passReward.heartRecovered, isTrue);
    expect(passReward.newHearts, 1);
    expect(passReward.pointsEarned, 5);

    final userDoc = (await db.collection('users').doc('u1').get()).data()!;
    expect(userDoc['hearts'], 1);
    expect(userDoc['points'], 835);
    expect(userDoc['totalPoints'], 9165);
    final lbDoc =
        (await db.collection('leaderboard').doc('u1').get()).data()!;
    expect(lbDoc['totalPoints'], 9165);
  });

  testWidgets(
      'SrsReviewScreen completes full review at 360px and shows SM-2 feedback + free heart',
      (tester) async {
    SharedPreferences.setMockInitialValues({'isSoundEnabled': false});
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = FakeFirebaseFirestore();
    final auth =
        MockFirebaseAuth(mockUser: MockUser(uid: 'u1'), signedIn: true);
    await db.collection('users').doc('u1').set({
      'uid': 'u1',
      'name': 'Genos Men',
      'hearts': 0,
      'points': 830,
      'totalPoints': 9160,
      'dayStreak': 2,
    });
    final srs = _WidgetTestSrsService(firestore: db, auth: auth);

    await tester.pumpWidget(
      MaterialApp(
        home: SrsReviewScreen(
          includeUpcoming: true,
          forHeartRecovery: true,
          srsService: srs,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Không mất tim'), findsOneWidget);
    expect(find.text('Đáng tin cậy'), findsOneWidget);

    await tester.tap(find.text('Đáng tin cậy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KIỂM TRA'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Chính xác!'), findsOneWidget);
    expect(find.textContaining('Sẽ nhắc ôn lại sau 3 ngày'), findsOneWidget);

    await tester.tap(find.text('HOÀN TẤT ÔN TẬP'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Hoàn thành ôn tập!'), findsOneWidget);
    expect(find.text('+1 Tim miễn phí! (1/5)'), findsOneWidget);
    expect((await db.collection('users').doc('u1').get()).data()?['hearts'], 1);
  });

  testWidgets(
      'SrsReviewScreen renders speaking mistake with mic card and advances SM-2 on pass',
      (tester) async {
    SharedPreferences.setMockInitialValues({'isSoundEnabled': false});
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = FakeFirebaseFirestore();
    final auth =
        MockFirebaseAuth(mockUser: MockUser(uid: 'u_spk'), signedIn: true);
    await db.collection('users').doc('u_spk').set({
      'uid': 'u_spk',
      'name': 'Genos Men',
      'hearts': 3,
      'points': 100,
      'totalPoints': 500,
      'dayStreak': 2,
    });

    final srs = _SpeakingSrsTestService(firestore: db, auth: auth);
    await tester.pumpWidget(
      MaterialApp(
        home: SrsReviewScreen(
          includeUpcoming: true,
          srsService: srs,
          speechRecognizer: _FakeSrsSpeechRecognizer('communicate'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('communicate'), findsOneWidget);
    expect(find.text('Chưa tiện nói (Để lần sau)'), findsOneWidget);

    final micFinder = find.byIcon(Icons.mic_rounded);
    await tester.ensureVisible(micFinder);
    await tester.pumpAndSettle();
    await tester.tap(micFinder);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(srs.submittedQuestionId, 'sw_v1_A1_01');
    expect(srs.submittedAnswer, 'communicate');
    expect(find.text('Chính xác!'), findsOneWidget);
    expect(find.textContaining('Sẽ nhắc ôn lại sau 3 ngày'), findsOneWidget);
  });
}
