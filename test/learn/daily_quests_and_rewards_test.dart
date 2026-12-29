import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/home/screens/profile_screen.dart';
import 'package:hisuesl/features/home/services/achievement_service.dart';
import 'package:hisuesl/features/home/services/daily_quest_service.dart';
import 'package:hisuesl/features/learn/services/progress_service.dart';
import 'package:hisuesl/features/learn/services/quiz_service.dart';
import 'package:hisuesl/features/srs/services/srs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('DailyQuestService business rules & hooks', () {
    test('daily check-in rewards +100 once per day and resets on next calendar day',
        () async {
      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_daily'), signedIn: true);
      final day1 = DateTime(2026, 12, 29, 9, 0);
      final day2 = DateTime(2026, 12, 30, 8, 0);

      await db.collection('users').doc('u_daily').set({
        'uid': 'u_daily',
        'name': 'Daily Learner',
        'points': 200,
        'totalPoints': 200,
        'dayStreak': 1,
        'lastLearnDate': day1,
      });

      final service = DailyQuestService(
        firestore: db,
        auth: auth,
        syncBackend: false,
      );

      final claim1 =
          await service.claimDailyQuest(DailyQuestService.checkinId, now: day1);
      expect(claim1.claimed, isTrue);
      expect(claim1.rewardPoints, 100);
      expect(claim1.title, 'Điểm danh hằng ngày');

      final after1 = (await db.collection('users').doc('u_daily').get()).data()!;
      expect(after1['points'], 300);
      expect(after1['totalPoints'], 300);

      // Anti-double-claim on same day
      final dup =
          await service.claimDailyQuest(DailyQuestService.checkinId, now: day1);
      expect(dup.claimed, isFalse);
      expect(dup.alreadyClaimed, isTrue);
      expect(dup.rewardPoints, 0);

      // Midnight rollover: next day resets dailyQuests/{YYYY-MM-DD} cleanly
      final claimDay2 =
          await service.claimDailyQuest(DailyQuestService.checkinId, now: day2);
      expect(claimDay2.claimed, isTrue);
      expect(claimDay2.rewardPoints, 100);

      final after2 = (await db.collection('users').doc('u_daily').get()).data()!;
      expect(after2['totalPoints'], 400);
    });

    test('new vocabulary unit unlocks +300 ONLY on first-time completion, not repeats',
        () async {
      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_vocab'), signedIn: true);
      final day1 = DateTime(2026, 12, 29, 10, 0);
      final day2 = DateTime(2026, 12, 30, 10, 0);

      await db.collection('users').doc('u_vocab').set({
        'uid': 'u_vocab',
        'name': 'Vocab Learner',
        'points': 0,
        'totalPoints': 0,
        'dayStreak': 0,
        'learnedUnits': <int>[],
      });

      final daily = DailyQuestService(
        firestore: db,
        auth: auth,
        syncBackend: false,
      );
      final progress = ProgressService(
        firestore: db,
        userId: () => 'u_vocab',
        syncBackend: false,
      );

      // Before finishing any new vocab unit, claim is blocked
      final premature =
          await daily.claimDailyQuest(DailyQuestService.newVocabId, now: day1);
      expect(premature.claimed, isFalse);

      // Complete unit 1 (A1) for the first time -> records newVocabCompleted = 1
      await progress.completeVocabulary(1, 'A1', now: day1);

      final claim =
          await daily.claimDailyQuest(DailyQuestService.newVocabId, now: day1);
      expect(claim.claimed, isTrue);
      expect(claim.rewardPoints, 300);

      final afterClaim =
          (await db.collection('users').doc('u_vocab').get()).data()!;
      expect(afterClaim['points'], 300);
      expect(afterClaim['totalPoints'], 300);

      // Re-studying the SAME already-completed unit (1, A1) on day 2 must NOT unlock daily_new_vocab!
      await progress.completeVocabulary(1, 'A1', now: day2);
      final repeatClaim =
          await daily.claimDailyQuest(DailyQuestService.newVocabId, now: day2);
      expect(repeatClaim.claimed, isFalse);

      // Studying a BRAND-NEW unit (2, A1) on day 2 DOES unlock daily_new_vocab!
      await progress.completeVocabulary(2, 'A1', now: day2);
      final newUnitClaim =
          await daily.claimDailyQuest(DailyQuestService.newVocabId, now: day2);
      expect(newUnitClaim.claimed, isTrue);
      expect(newUnitClaim.rewardPoints, 300);
    });

    test('new passed quiz unlocks +500 ONLY on first-time pass, not fail or repeat',
        () async {
      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_quiz'), signedIn: true);

      await db.collection('users').doc('u_quiz').set({
        'uid': 'u_quiz',
        'name': 'Quiz Learner',
        'points': 0,
        'totalPoints': 0,
        'dayStreak': 0,
        'learnedUnits': <int>[],
      });

      final daily = DailyQuestService(
        firestore: db,
        auth: auth,
        syncBackend: false,
      );
      final quiz = QuizService(firestore: db, auth: auth);

      // 1. Failed quiz (5/10 = 50% < 70%) must NOT unlock daily_new_quiz
      await quiz.finishQuiz(
        50,
        1,
        level: 'A1',
        correctCount: 5,
        totalQuestions: 10,
        attemptId: 'att_fail_1',
      );
      final afterFail =
          await daily.claimDailyQuest(DailyQuestService.newQuizId);
      expect(afterFail.claimed, isFalse);

      // 2. First-time passed quiz (8/10 = 80%) unlocks daily_new_quiz (+500)
      await quiz.finishQuiz(
        100,
        1,
        level: 'A1',
        correctCount: 8,
        totalQuestions: 10,
        attemptId: 'att_pass_1',
      );
      final afterPass =
          await daily.claimDailyQuest(DailyQuestService.newQuizId);
      expect(afterPass.claimed, isTrue);
      expect(afterPass.rewardPoints, 500);

      // 3. Verify totalPoints = 50 (fail) + 100 (pass) + 500 (daily quest) = 650
      final userDoc =
          (await db.collection('users').doc('u_quiz').get()).data()!;
      expect(userDoc['totalPoints'], 650);

      // 4. Re-passing unit 1 (A1) does NOT increment newQuizPassed beyond 1
      await quiz.finishQuiz(
        100,
        1,
        level: 'A1',
        correctCount: 10,
        totalQuestions: 10,
        attemptId: 'att_pass_repeat',
      );
      final todayDoc = (await daily.todayDocRef(uid: 'u_quiz')!.get()).data()!;
      expect(todayDoc['newQuizPassed'], 1);
    });

    test('SRS review session unlocks +150 daily reward', () async {
      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_srs'), signedIn: true);

      await db.collection('users').doc('u_srs').set({
        'uid': 'u_srs',
        'name': 'SRS Learner',
        'points': 100,
        'totalPoints': 100,
        'hearts': 5,
        'dayStreak': 0,
      });

      final srs = SrsService(firestore: db, auth: auth, syncBackend: false);
      final daily = DailyQuestService(
        firestore: db,
        auth: auth,
        syncBackend: false,
      );

      // Blocked before doing an SRS review
      expect(
        (await daily.claimDailyQuest(DailyQuestService.srsReviewId)).claimed,
        isFalse,
      );

      await srs.completeSessionReward(correctCount: 3, totalCount: 4);

      final claim = await daily.claimDailyQuest(DailyQuestService.srsReviewId);
      expect(claim.claimed, isTrue);
      expect(claim.rewardPoints, 150);
    });
  });

  group('ProfileScreen interactive tap-to-claim UI', () {
    testWidgets(
      'tapping completed daily quest shows instant dialog, updates points, and shows "Đã nhận" without check mark',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = FakeFirebaseFirestore();
        final auth = MockFirebaseAuth(
          mockUser: MockUser(uid: 'u_ui'),
          signedIn: true,
        );
        final now = DateTime.now();

        await db.collection('users').doc('u_ui').set({
          'uid': 'u_ui',
          'name': 'Học Viên Test',
          'email': 'test@hisuesl.io.vn',
          'level': 'A1',
          'points': 200,
          'totalPoints': 200,
          'dayStreak': 0,
          'loginStreak': 1,
          'lastLoginDate': now,
          'learnedUnits': <int>[],
          'achievements': <String>[],
        });

        final daily = DailyQuestService(
          firestore: db,
          auth: auth,
          syncBackend: false,
        );
        final ach = AchievementService(
          firestore: db,
          auth: auth,
          syncBackend: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: ProfileScreen(
              firestore: db,
              auth: auth,
              dailyQuestService: daily,
              achievementService: ach,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nhiệm vụ hằng ngày'), findsOneWidget);
        expect(find.text('Thành tựu'), findsOneWidget);
        // Learning streak stays 0 while login-streak achievement shows 1/3!
        expect(find.text('0 🔥'), findsOneWidget);
        expect(find.text('1/3'), findsOneWidget);
        expect(find.text('Điểm danh hằng ngày'), findsOneWidget);
        expect(find.text('+100'), findsOneWidget);
        expect(find.text('Đã nhận'), findsNothing);

        // Scroll to the check-in quest and tap to claim directly!
        await tester.ensureVisible(find.text('Điểm danh hằng ngày'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Điểm danh hằng ngày'));
        await tester.pumpAndSettle();

        // Immediate reward popup appears right away (no restart required!)
        expect(find.text('Nhận thưởng thành công!'), findsOneWidget);
        expect(find.text('+100 điểm'), findsOneWidget);

        // Close dialog
        await tester.tap(find.text('TUYỆT VỜI'));
        await tester.pumpAndSettle();

        // Card flips immediately to "Đã nhận" with STRICTLY NO "✓"
        expect(find.text('Đã nhận'), findsOneWidget);
        expect(find.textContaining('✓'), findsNothing);

        // Firestore balance updated atomically
        final fresh = (await db.collection('users').doc('u_ui').get()).data()!;
        expect(fresh['points'], 300);
        expect(fresh['totalPoints'], 300);
      },
    );
  });
}
