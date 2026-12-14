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
import 'package:hisuesl/features/srs/screens/srs_overview_screen.dart';
import 'package:hisuesl/features/srs/screens/srs_review_screen.dart';
import 'package:hisuesl/features/srs/services/srs_service.dart';
import 'package:hisuesl/widgets/safe_dongle_text.dart';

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
    bool excludeSpeaking = false,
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
    dynamic answer, {
    bool isRetry = false,
  }) async {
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
  final List<({String questionId, dynamic answer, bool isRetry})> calls = [];
  final bool itemIsDue;

  _WidgetTestSrsService({
    required super.firestore,
    required super.auth,
    this.itemIsDue = true,
  }) : super(syncBackend: false);

  @override
  Future<SrsQueueResponse> fetchQueue({
    int limit = 10,
    bool includeUpcoming = false,
    bool excludeSpeaking = false,
  }) async {
    return SrsQueueResponse(
      summary: SrsSummary(
        totalMistakes: 1,
        dueCount: itemIsDue ? 1 : 0,
        masteredCount: 0,
        nextDueAt: itemIsDue ? null : DateTime.now().add(const Duration(days: 2)),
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
          intervalDays: itemIsDue ? 1 : 3,
          nextReviewAt: itemIsDue
              ? DateTime(2026, 12, 9, 8, 0)
              : DateTime.now().add(const Duration(days: 2)),
          isDue: itemIsDue,
          masteryStage: itemIsDue ? 'learning' : 'reviewing',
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
    dynamic answer, {
    bool isRetry = false,
  }) async {
    calls.add((questionId: questionId, answer: answer, isRetry: isRetry));
    final isCorrect = answer == 'Đáng tin cậy';
    if (isRetry) {
      return SrsReviewResult(
        questionId: questionId,
        isCorrect: isCorrect,
        displayAnswer: 'Đáng tin cậy',
        explanation: '"reliable" (/rɪˈlaɪəbl/) có nghĩa là "đáng tin cậy".',
        wrongCount: 3,
        correctStreak: 0,
        easeFactor: 1.9,
        intervalDays: 1,
        nextReviewAt: DateTime(2026, 12, 10, 8, 0),
        masteryStage: 'learning',
        scheduleUpdated: false,
        reviewMode: 'retry',
      );
    }
    if (!itemIsDue && isCorrect) {
      return SrsReviewResult(
        questionId: questionId,
        isCorrect: true,
        displayAnswer: 'Đáng tin cậy',
        explanation: '"reliable" (/rɪˈlaɪəbl/) có nghĩa là "đáng tin cậy".',
        wrongCount: 2,
        correctStreak: 1,
        easeFactor: 2.2,
        intervalDays: 3,
        nextReviewAt: DateTime(2026, 12, 12, 8, 0),
        masteryStage: 'reviewing',
        scheduleUpdated: false,
        reviewMode: 'early_cooldown',
      );
    }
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
      scheduleUpdated: true,
      reviewMode: itemIsDue ? 'due' : 'early',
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

    // 60% (6/10) does NOT pass or recover heart (threshold is 70%)
    final fail60Reward = await srs.completeSessionReward(
      correctCount: 6,
      totalCount: 10,
      recoverHeart: true,
    );
    expect(fail60Reward.passed, isFalse);
    expect(fail60Reward.heartRecovered, isFalse);
    expect((await db.collection('users').doc('u1').get()).data()?['hearts'], 0);

    // >= 70% recovers +1 heart and awards +5 XP per correct answer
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
    expect(userDoc['points'], 865);
    expect(userDoc['totalPoints'], 9195);
    final lbDoc =
        (await db.collection('leaderboard').doc('u1').get()).data()!;
    expect(lbDoc['totalPoints'], 9195);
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
    expect(find.text('Chủ đề: Chào hỏi'), findsOneWidget);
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
    expect(find.text('Làm tốt lắm!'), findsOneWidget);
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

  test(
      'SrsService prevents early-practice point farming and caps free hearts at 2/day',
      () async {
    final db = FakeFirebaseFirestore();
    final auth =
        MockFirebaseAuth(mockUser: MockUser(uid: 'u_cap'), signedIn: true);
    await db.collection('users').doc('u_cap').set({
      'uid': 'u_cap',
      'name': 'Learner Cap',
      'hearts': 0,
      'points': 100,
      'totalPoints': 100,
      'dayStreak': 1,
    });

    final srs = SrsService(firestore: db, auth: auth, syncBackend: false);

    // Pure early practice gives 0 leaderboard points, but can recover +1 heart (1/2 today)
    final r1 = await srs.completeSessionReward(
      correctCount: 5,
      totalCount: 5,
      dueCorrectCount: 0,
      recoverHeart: true,
      isEarlyPractice: true,
    );
    expect(r1.pointsEarned, 0);
    expect(r1.heartRecovered, isTrue);
    expect(r1.newHearts, 1);
    expect(r1.heartCapReached, isFalse);

    // 2nd heart recovery succeeds (2/2 today)
    final r2 = await srs.completeSessionReward(
      correctCount: 5,
      totalCount: 5,
      dueCorrectCount: 0,
      recoverHeart: true,
      isEarlyPractice: true,
    );
    expect(r2.pointsEarned, 0);
    expect(r2.heartRecovered, isTrue);
    expect(r2.newHearts, 2);

    // 3rd heart recovery on same day is blocked by cap
    final r3 = await srs.completeSessionReward(
      correctCount: 5,
      totalCount: 5,
      dueCorrectCount: 0,
      recoverHeart: true,
      isEarlyPractice: true,
    );
    expect(r3.heartRecovered, isFalse);
    expect(r3.heartCapReached, isTrue);
    expect(r3.newHearts, 2);
    expect((await db.collection('users').doc('u_cap').get()).data()?['points'],
        100);
  });

  test(
      'SrsSummary lifecycle separates active, upcoming, and graduated mastered counts',
      () {
    final active = SrsSummary.fromJson({
      'total_mistakes': 11,
      'active_count': 7,
      'due_count': 0,
      'upcoming_count': 7,
      'mastered_count': 4,
      'next_due_at':
          DateTime.now().add(const Duration(hours: 30)).toIso8601String(),
      'heart_recoveries_today': 2,
      'heart_recovery_limit': 2,
      'can_recover_heart': false,
    });
    expect(active.activeCount, 7);
    expect(active.upcomingCount, 7);
    expect(active.masteredCount, 4);
    expect(active.daysUntilNextDue(), 2);
    expect(active.canRecoverHeart, isFalse);

    final graduated = SrsSummary.fromJson({
      'total_mistakes': 5,
      'active_count': 0,
      'due_count': 0,
      'upcoming_count': 0,
      'mastered_count': 5,
    });
    expect(graduated.activeCount, 0);
    expect(graduated.upcomingCount, 0);
  });

  testWidgets(
      'SrsReviewScreen triggers immediate remediation round on wrong answer and sends isRetry=true',
      (tester) async {
    SharedPreferences.setMockInitialValues({'isSoundEnabled': false});
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = FakeFirebaseFirestore();
    final auth =
        MockFirebaseAuth(mockUser: MockUser(uid: 'u_rem'), signedIn: true);
    await db.collection('users').doc('u_rem').set({
      'uid': 'u_rem',
      'name': 'Remediation User',
      'hearts': 5,
      'points': 100,
      'totalPoints': 100,
      'dayStreak': 1,
    });
    final srs =
        _WidgetTestSrsService(firestore: db, auth: auth, itemIsDue: true);

    await tester.pumpWidget(
      MaterialApp(
        home: SrsReviewScreen(includeUpcoming: false, srsService: srs),
      ),
    );
    await tester.pumpAndSettle();

    // First pass: intentionally pick WRONG answer
    await tester.tap(find.text('Thất vọng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KIỂM TRA'));
    await tester.pumpAndSettle();

    expect(find.text('Cần ôn thêm!'), findsOneWidget);
    expect(find.text('SỬA 1 CÂU VỪA NHẦM'), findsOneWidget);
    expect(srs.calls.length, 1);
    expect(srs.calls.first.isRetry, isFalse);

    // Enter remediation round
    await tester.tap(find.text('SỬA 1 CÂU VỪA NHẦM'));
    await tester.pumpAndSettle();

    expect(find.text('Cùng sửa lại câu vừa sai (1/1)'), findsOneWidget);

    // Now answer correctly in remediation
    await tester.tap(find.text('Đáng tin cậy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KIỂM TRA'));
    await tester.pumpAndSettle();

    expect(srs.calls.length, 2);
    expect(srs.calls[1].isRetry, isTrue);
    expect(find.textContaining('Đã sửa đúng!'), findsOneWidget);

    await tester.tap(find.text('HOÀN TẤT ÔN TẬP'));
    await tester.pumpAndSettle();

    // First-pass score was 0/1 -> truthful title "Chưa đạt lượt ôn này", plus remediation badge
    expect(find.text('Chưa đạt lượt ôn này'), findsOneWidget);
    expect(find.text('Đã sửa đúng 1 câu vừa nhầm!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'SrsReviewScreen in early-practice mode shows free-practice badge and awards 0 points',
      (tester) async {
    SharedPreferences.setMockInitialValues({'isSoundEnabled': false});
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = FakeFirebaseFirestore();
    final auth =
        MockFirebaseAuth(mockUser: MockUser(uid: 'u_early'), signedIn: true);
    await db.collection('users').doc('u_early').set({
      'uid': 'u_early',
      'name': 'Early User',
      'hearts': 5,
      'points': 200,
      'totalPoints': 200,
      'dayStreak': 1,
    });
    final srs =
        _WidgetTestSrsService(firestore: db, auth: auth, itemIsDue: false);

    await tester.pumpWidget(
      MaterialApp(
        home: SrsReviewScreen(includeUpcoming: true, srsService: srs),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Luyện thêm'), findsOneWidget);
    expect(find.text('Chủ đề: Chào hỏi'), findsOneWidget);

    await tester.tap(find.text('Đáng tin cậy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('KIỂM TRA'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Câu này đã nâng bậc hôm nay — giữ lịch sau 3 ngày'),
        findsOneWidget);

    await tester.tap(find.text('HOÀN TẤT ÔN TẬP'));
    await tester.pumpAndSettle();

    expect(find.text('Làm tốt lắm!'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Luyện thêm'),
      ),
      findsOneWidget,
    );
    expect((await db.collection('users').doc('u_early').get()).data()?['points'],
        200);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'SrsOverviewScreen shows readable list, Topic/Level format, 70% heart banner, and speaking filter toggle at 360px',
      (tester) async {
    SharedPreferences.setMockInitialValues({'isSoundEnabled': false});
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = FakeFirebaseFirestore();
    final auth =
        MockFirebaseAuth(mockUser: MockUser(uid: 'u_ov'), signedIn: true);
    final srs = _OverviewTestSrsService(firestore: db, auth: auth);

    await tester.pumpWidget(
      MaterialApp(
        home: SrsOverviewScreen(
          forHeartRecovery: true,
          srsService: srs,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Đã xong lượt ôn hôm nay!'), findsOneWidget);
    expect(find.text('Đạt từ 70% trở lên để nhận +1 tim miễn phí ♥'),
        findsOneWidget);
    expect(find.bySemanticsLabel('ÔN 2 CÂU CẦN ƯU TIÊN'), findsOneWidget);

    // Scroll to verify mistake cards render with clean "Chủ đề: ..." and priority tier badge
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Chủ đề: Thời tiết'),
      150,
      scrollable: scrollable,
    );
    expect(find.text('Chủ đề: Thời tiết'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is SafeDongleText && w.text == 'Ưu tiên cao • 1 ngày',
      ),
      findsWidgets,
    );
    await tester.scrollUntilVisible(
      find.text('Chủ đề: Chào hỏi'),
      150,
      scrollable: scrollable,
    );
    expect(find.text('Chủ đề: Chào hỏi'), findsOneWidget);

    // Scroll back up to the speaking toggle and tap it to exclude speaking items
    await tester.scrollUntilVisible(
      find.text('Bao gồm câu phát âm (Micro)'),
      -200,
      scrollable: scrollable,
    );
    await tester.ensureVisible(find.text('Bao gồm câu phát âm (Micro)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bao gồm câu phát âm (Micro)'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('ÔN 1 CÂU CẦN ƯU TIÊN'), findsOneWidget);
    expect(find.text('Chủ đề: Chào hỏi'), findsNothing);
  });

  test('SafeDongleText splits Ưu/ƯU/ưu into separate shaping runs cleanly', () {
    expect(
      SafeDongleText.splitShapingRuns('ÔN 5 CÂU CẦN ƯU TIÊN'),
      ['ÔN 5 CÂU CẦN Ư', 'U TIÊN'],
    );
    expect(
      SafeDongleText.splitShapingRuns('Ưu tiên cao • 1 ngày'),
      ['Ư', 'u tiên cao • 1 ngày'],
    );
    expect(
      SafeDongleText.splitShapingRuns('Đang lưu kết quả'),
      ['Đang lư', 'u kết quả'],
    );
    expect(
      SafeDongleText.splitShapingRuns('ÔN 5 CÂU NGAY'),
      ['ÔN 5 CÂU NGAY'],
    );
  });

  test('SrsItem.priorityLabel reflects 4-stage 1-3-7-10-14 ladder accurately', () {
    SrsItem mk(int streak, {bool due = false}) => SrsItem(
          questionId: 'q1',
          unitId: 1,
          unitTitle: 'Thời tiết',
          cefrLevel: 'B1',
          wrongCount: 1,
          correctStreak: streak,
          easeFactor: 2.3,
          intervalDays: 1,
          nextReviewAt: null,
          isDue: due,
          masteryStage: 'reviewing',
          question: QuestionModel(
            id: 'q1',
            unitId: 1,
            cefrLevel: 'B1',
            type: QuestionType.typing,
            questionText: 'test',
          ),
        );

    expect(mk(0, due: true).priorityLabel, 'Cần ôn hôm nay');
    expect(mk(0).priorityLabel, 'Ưu tiên cao • 1 ngày');
    expect(mk(1).priorityLabel, 'Đang củng cố • 3 ngày');
    expect(mk(2).priorityLabel, 'Cần nhắc lại • 7 ngày');
    expect(mk(3).priorityLabel, 'Sắp nhớ vững • 10 ngày');
  });
}

class _OverviewTestSrsService extends SrsService {
  _OverviewTestSrsService({required super.firestore, required super.auth})
      : super(syncBackend: false);

  @override
  Future<SrsQueueResponse> fetchQueue({
    int limit = 10,
    bool includeUpcoming = false,
    bool excludeSpeaking = false,
  }) async {
    final items = <SrsItem>[
      SrsItem(
        questionId: 'q2_B1_01',
        unitId: 2,
        unitTitle: 'Thời tiết',
        cefrLevel: 'B1',
        wrongCount: 2,
        correctStreak: 0,
        easeFactor: 2.1,
        intervalDays: 1,
        nextReviewAt: DateTime.now().add(const Duration(hours: 20)),
        isDue: false,
        masteryStage: 'learning',
        question: QuestionModel(
          id: 'q2_B1_01',
          unitId: 2,
          cefrLevel: 'B1',
          type: QuestionType.arrange,
          questionText: 'Sắp xếp thành câu đúng. Từ trọng tâm: heating.',
          options: const ['We', 'turned', 'the', 'heating', 'on.'],
        ),
      ),
      if (!excludeSpeaking)
        SrsItem.fromJson({
          'question_id': 'sw_v1_B1_01',
          'unit_id': 1,
          'unit_title': 'Chào hỏi',
          'cefr_level': 'B1',
          'wrong_count': 1,
          'correct_streak': 0,
          'ease_factor': 2.5,
          'interval_days': 1,
          'next_review_at':
              DateTime.now().add(const Duration(hours: 20)).toIso8601String(),
          'is_due': false,
          'mastery_stage': 'learning',
          'type': 'speaking',
          'question_text': 'communicate',
          'speaking': {
            'vocab_id': 'v1_B1_01',
            'target_text': 'communicate',
            'pronunciation': '/kəˈmjuːnɪkeɪt/',
            'meaning': 'giao tiếp',
            'focus_word': 'communicate',
            'is_sentence': false,
          },
        }),
    ];

    return SrsQueueResponse(
      summary: SrsSummary(
        totalMistakes: 2,
        activeCount: 2,
        dueCount: 0,
        upcomingCount: 2,
        masteredCount: 0,
        nextDueAt: DateTime.now().add(const Duration(hours: 20)),
      ),
      items: items,
    );
  }
}
