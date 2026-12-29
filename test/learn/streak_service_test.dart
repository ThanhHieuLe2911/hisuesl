import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/services/streak_service.dart';
import 'package:hisuesl/features/learn/services/progress_service.dart';
import 'package:hisuesl/features/srs/services/srs_service.dart';
import 'package:hisuesl/widgets/streak_dialogs.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('StreakService calendar-day 00:00 rules (Duolingo model)', () {
    test('18:00 Dec 14 -> 23:50 Dec 15 is consecutive (diff=1) and increments streak', () {
      final lastLearn = DateTime(2026, 12, 14, 18, 0);
      final lateNextDay = DateTime(2026, 12, 15, 23, 50);

      final snap = StreakService.evaluate(
        rawStreak: 5,
        lastLearnDate: lastLearn,
        now: lateNextDay,
      );
      expect(snap.effectiveStreak, 5);
      expect(snap.isBroken, isFalse);
      expect(snap.learnedToday, isFalse);
      expect(snap.visualState, StreakVisualState.pendingToday);
      expect(snap.remainingBeforeMidnight, const Duration(minutes: 10));

      final next = StreakService.computeNextStreak(
        currentStreak: 5,
        lastLearnDate: lastLearn,
        now: lateNextDay,
      );
      expect(next.nextStreak, 6);
      expect(next.incremented, isTrue);
      expect(next.restartedFromZero, isFalse);
    });

    test('same calendar day does not double-increment streak', () {
      final morning = DateTime(2026, 12, 14, 8, 15);
      final night = DateTime(2026, 12, 14, 22, 30);

      final snap = StreakService.evaluate(
        rawStreak: 3,
        lastLearnDate: morning,
        now: night,
      );
      expect(snap.effectiveStreak, 3);
      expect(snap.learnedToday, isTrue);
      expect(snap.visualState, StreakVisualState.activeToday);

      final next = StreakService.computeNextStreak(
        currentStreak: 3,
        lastLearnDate: morning,
        now: night,
      );
      expect(next.nextStreak, 3);
      expect(next.incremented, isFalse);
    });

    test('missing a full calendar day (18:00 Dec 14 -> 00:05 Dec 16) breaks streak to 0 and alerts once', () async {
      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_lost'), signedIn: true);
      final dec14 = DateTime(2026, 12, 14, 18, 0);
      final dec16 = DateTime(2026, 12, 16, 0, 5);

      await db.collection('users').doc('u_lost').set({
        'uid': 'u_lost',
        'name': 'Genos',
        'dayStreak': 7,
        'totalPoints': 1200,
        'points': 500,
        'lastLearnDate': dec14,
      });
      await db.collection('leaderboard').doc('u_lost').set({
        'uid': 'u_lost',
        'name': 'Genos',
        'dayStreak': 7,
        'totalPoints': 1200,
      });

      final service =
          StreakService(firestore: db, auth: auth, syncBackend: false);

      // First app open on Dec 16 resets stale 7 -> 0 and reports previousStreak = 7
      final reset = await service.checkAndResetExpiredStreak(now: dec16);
      expect(reset.wasReset, isTrue);
      expect(reset.previousStreak, 7);

      final userAfter = (await db.collection('users').doc('u_lost').get()).data()!;
      expect(userAfter['dayStreak'], 0);
      final lbAfter =
          (await db.collection('leaderboard').doc('u_lost').get()).data()!;
      expect(lbAfter['dayStreak'], 0);

      // Second app open does NOT re-trigger the lost-streak dialog
      final secondCheck = await service.checkAndResetExpiredStreak(now: dec16);
      expect(secondCheck.wasReset, isFalse);

      // Completing 1 learning activity lights streak back up to day 1!
      final learned = await service.recordDailyLearning(now: dec16);
      expect(learned.newStreak, 1);
      expect(learned.incrementedToday, isTrue);
      expect(learned.restartedFromZero, isTrue);
      expect(
        (await db.collection('users').doc('u_lost').get()).data()?['dayStreak'],
        1,
      );
    });

    test('Flashcard vocabulary completion and SRS review both keep/extend daily streak', () async {
      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_multi'), signedIn: true);
      final yesterday = DateTime.now().subtract(const Duration(days: 1));

      await db.collection('users').doc('u_multi').set({
        'uid': 'u_multi',
        'name': 'Learner Multi',
        'dayStreak': 4,
        'hearts': 5,
        'points': 100,
        'totalPoints': 100,
        'learnedUnits': [],
        'lastLearnDate': yesterday,
      });

      // 1. Completing Flashcard deck today extends streak 4 -> 5
      final progress = ProgressService(
        firestore: db,
        userId: () => 'u_multi',
        syncBackend: false,
      );
      await progress.completeVocabulary(1, 'B1');
      expect(
        (await db.collection('users').doc('u_multi').get()).data()?['dayStreak'],
        5,
      );

      // 2. Completing SRS review on the SAME day does not double-count (stays 5)
      final srs = SrsService(firestore: db, auth: auth, syncBackend: false);
      final sameDayReward = await srs.completeSessionReward(
        correctCount: 4,
        totalCount: 5,
      );
      expect(sameDayReward.newDayStreak, 5);
      expect(sameDayReward.streakIncremented, isFalse);

      // 3. Set lastLearnDate back to yesterday -> SRS review extends streak 5 -> 6!
      await db.collection('users').doc('u_multi').update({
        'lastLearnDate': yesterday,
      });
      final nextDayReward = await srs.completeSessionReward(
        correctCount: 5,
        totalCount: 5,
      );
      expect(nextDayReward.newDayStreak, 6);
      expect(nextDayReward.streakIncremented, isTrue);
      expect(
        (await db.collection('leaderboard').doc('u_multi').get())
            .data()?['dayStreak'],
        6,
      );
    });

    test('recordDailyLogin tracks loginStreak independently without modifying learning dayStreak',
        () async {
      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_login'), signedIn: true);

      await db.collection('users').doc('u_login').set({
        'uid': 'u_login',
        'name': 'Login Streak',
        'dayStreak': 0,
        'totalPoints': 100,
        'points': 100,
      });

      final service =
          StreakService(firestore: db, auth: auth, syncBackend: false);

      // Day 1 morning: loginStreak 0 -> 1, learning dayStreak stays 0!
      final day1Morning = DateTime(2026, 12, 27, 9, 0);
      final r1 = await service.recordDailyLogin(now: day1Morning);
      expect(r1.newStreak, 1);
      expect(r1.incrementedToday, isTrue);
      expect(r1.wasBroken, isFalse);

      final docDay1 = (await db.collection('users').doc('u_login').get()).data()!;
      expect(docDay1['loginStreak'], 1);
      expect(docDay1['dayStreak'], 0);

      // Day 1 night: stays 1 (no double increment)
      final day1Night = DateTime(2026, 12, 27, 23, 30);
      final r1Again = await service.recordDailyLogin(now: day1Night);
      expect(r1Again.newStreak, 1);
      expect(r1Again.incrementedToday, isFalse);

      // Day 2: 1 -> 2
      final day2 = DateTime(2026, 12, 28, 8, 15);
      final r2 = await service.recordDailyLogin(now: day2);
      expect(r2.newStreak, 2);
      expect(r2.incrementedToday, isTrue);
      expect(r2.wasBroken, isFalse);

      // Day 3: 2 -> 3
      final day3 = DateTime(2026, 12, 29, 7, 0);
      final r3 = await service.recordDailyLogin(now: day3);
      expect(r3.newStreak, 3);
      expect(r3.incrementedToday, isTrue);
      expect(r3.wasBroken, isFalse);

      // Skip Dec 30 completely, return on Dec 31 -> broken loginStreak 3, restarts at day 1
      final day5 = DateTime(2026, 12, 31, 0, 5);
      final rBroken = await service.recordDailyLogin(now: day5);
      expect(rBroken.wasBroken, isTrue);
      expect(rBroken.previousBrokenStreak, 3);
      expect(rBroken.newStreak, 1);
      final docAfter = (await db.collection('users').doc('u_login').get()).data()!;
      expect(docAfter['loginStreak'], 1);
      expect(docAfter['dayStreak'], 0);
    });
  });

  group('Streak Dialogs Widget Tests (360px)', () {
    testWidgets('showStreakBrokenDialog renders cleanly at 360px and closes on button tap',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () =>
                    showStreakBrokenDialog(ctx, previousStreak: 7),
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Chuỗi 7 ngày đã kết thúc'), findsOneWidget);
      expect(find.text('BẮT ĐẦU LẠI NGAY'), findsOneWidget);

      await tester.ensureVisible(find.text('BẮT ĐẦU LẠI NGAY'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('BẮT ĐẦU LẠI NGAY'));
      await tester.pumpAndSettle();
      expect(find.text('Chuỗi 7 ngày đã kết thúc'), findsNothing);
    });

    testWidgets('showStreakStatusDialog displays pendingToday countdown cleanly at 360px',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const pending = StreakSnapshot(
        effectiveStreak: 5,
        lostStreak: 0,
        isBroken: false,
        learnedToday: false,
        visualState: StreakVisualState.pendingToday,
        remainingBeforeMidnight: Duration(hours: 3, minutes: 25),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () =>
                    showStreakStatusDialog(ctx, snapshot: pending),
                child: const Text('STATUS'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('STATUS'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Chuỗi 5 ngày'), findsOneWidget);
      expect(find.text('Hôm nay chưa học • Còn 3g 25p'), findsOneWidget);
      expect(find.text('ĐÃ HIỂU'), findsOneWidget);
    });
  });
}
