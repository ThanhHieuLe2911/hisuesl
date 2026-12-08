import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/features/auth/screens/login_screen.dart';
import 'package:hisuesl/features/home/services/achievement_service.dart';
import 'package:hisuesl/features/home/widgets/heart_shop_sheet.dart';
import 'package:hisuesl/features/learn/services/level_progression_service.dart';
import 'package:hisuesl/features/learn/services/quiz_service.dart';
import 'package:hisuesl/widgets/ipa_markdown.dart';
import 'package:hisuesl/widgets/ipa_text.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('CefrLevel helpers', () {
    test('provides descriptions, labels, benchmarks, nextLevel and chest bonuses', () {
      for (final code in CefrLevel.codes) {
        expect(CefrLevel.labels[code], isNotEmpty);
        expect(CefrLevel.descriptions[code], isNotEmpty);
        expect(CefrLevel.bonusForChest(code), greaterThan(0));
        final bm = CefrLevel.benchmarkOf(code);
        expect(bm, isNotNull);
        expect(bm!.ielts, isNotEmpty);
        expect(bm.toeic, isNotEmpty);
        expect(bm.toeflIbt, isNotEmpty);
        expect(bm.cambridge, isNotEmpty);
        expect(bm.vstep, isNotEmpty);
        expect(bm.skills, isNotEmpty);
      }
      expect(CefrLevel.nextLevel('A1'), 'A2');
      expect(CefrLevel.nextLevel('A2'), 'B1');
      expect(CefrLevel.nextLevel('B1'), 'B2');
      expect(CefrLevel.nextLevel('B2'), isNull);
    });
  });

  group('UI Regression Guards (HeartShopSheet & ForgotPasswordDialog)', () {
    testWidgets('HeartShopSheet renders cleanly at 360px when full (no extra banner)',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: HeartShopSheet(currentPoints: 18830, currentHearts: 5),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Cửa hàng Tim'), findsOneWidget);
      expect(find.text('5/5'), findsOneWidget);
      expect(find.text('18830'), findsOneWidget);
      expect(find.textContaining('Tim đã đầy'), findsNothing);
    });

    testWidgets('HeartShopSheet shows compact guidance when 0/5 hearts and insufficient points',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: HeartShopSheet(currentPoints: 830, currentHearts: 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Thiếu 170 điểm để đổi tim'), findsOneWidget);
      expect(find.textContaining('Ôn Flashcard/Hisubot miễn phí'), findsOneWidget);
      expect(find.text('Thiếu 170 điểm'), findsOneWidget);
    });

    testWidgets('HeartShopSheet shows instant exchange banner when 0/5 hearts and enough points',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: HeartShopSheet(currentPoints: 2500, currentHearts: 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Hết tim! Chọn gói bên dưới để đổi ngay'), findsOneWidget);
    });

    testWidgets('ForgotPasswordDialog closes cleanly on cancel without controller crash',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  showDialog<String>(
                    context: ctx,
                    builder: (_) => ForgotPasswordDialog(
                      initialEmail: 'genos@gmail.com',
                      onSendReset: (_) async => 'Success',
                    ),
                  );
                },
                child: const Text('OPEN'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN'));
      await tester.pumpAndSettle();
      expect(find.text('Quên mật khẩu'), findsOneWidget);

      await tester.tap(find.text('HỦY'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Quên mật khẩu'), findsNothing);
    });
  });

  group('IpaMarkdownBuilder in Hisubot Markdown', () {
    testWidgets('renders /pleɪ ˈbeɪsbɔːl/ inline in uniform Noto Sans',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MarkdownBody(
              data:
                  'Từ có nghĩa là chơi bóng chày là **play baseball** (/pleɪ ˈbeɪsbɔːl/). Điểm 9/10.',
              extensionSet: hisubotMarkdownExtensionSet(),
              builders: {
                'ipa': IpaMarkdownBuilder(ipaColor: Colors.blueGrey.shade800),
              },
              styleSheet: MarkdownStyleSheet(
                p: const TextStyle(fontSize: 26, color: Colors.black87),
                strong: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      );

      final texts = tester.widgetList<Text>(find.byType(Text)).toList();
      final merged = texts.firstWhere(
        (t) => (t.textSpan?.toPlainText() ?? t.data ?? '').contains('/pleɪ'),
      );
      final rootSpan = merged.textSpan! as TextSpan;

      TextSpan? ipaSpan;
      void walk(InlineSpan span) {
        if (span is TextSpan) {
          if (span.text == '/pleɪ ˈbeɪsbɔːl/') ipaSpan = span;
          for (final child in span.children ?? const <InlineSpan>[]) {
            walk(child);
          }
        }
      }

      walk(rootSpan);
      expect(ipaSpan, isNotNull);
      expect(ipaSpan!.style?.fontFamily, contains('NotoSans'));
      expect(
        ipaSpan!.style?.fontSize,
        closeTo(26 * IpaText.inlineScaleRatio, 0.1),
      );
      expect(rootSpan.toPlainText(), contains('9/10'));
    });
  });

  group('LevelProgressionService (Chest & Switch Level)', () {
    test('stays locked until 100% units pass quiz, then levels up without double-claim',
        () async {
      final db = FakeFirebaseFirestore();
      final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u1'), signedIn: true);
      await db.collection('users').doc('u1').set({
        'uid': 'u1',
        'name': 'Học viên B1',
        'level': 'A1',
        'points': 100,
        'totalPoints': 100,
        'dayStreak': 2,
        'claimedLevelChests': <String>[],
      });

      // Pass 2 out of 3 topics
      for (final topicId in [1, 2]) {
        await db
            .collection('users')
            .doc('u1')
            .collection('unitProgress')
            .doc('${topicId}_A1')
            .set({
          'topicId': topicId,
          'cefrLevel': 'A1',
          'vocabularyCompleted': true,
          'quizPassed': true,
        });
      }

      final service = LevelProgressionService(
        firestore: db,
        auth: auth,
        syncBackend: false,
      );

      final locked = await service.claimChestAndLevelUp(
        currentLevel: 'A1',
        requiredTopicIds: [1, 2, 3],
      );
      expect(locked.unlocked, isFalse);
      expect(locked.completedCount, 2);
      expect(locked.totalCount, 3);
      expect((await db.collection('users').doc('u1').get()).data()?['level'], 'A1');

      // Pass the 3rd topic -> unlock chest & level up A1 -> A2
      await db
          .collection('users')
          .doc('u1')
          .collection('unitProgress')
          .doc('3_A1')
          .set({
        'topicId': 3,
        'cefrLevel': 'A1',
        'vocabularyCompleted': true,
        'quizPassed': true,
      });

      final claimed = await service.claimChestAndLevelUp(
        currentLevel: 'A1',
        requiredTopicIds: [1, 2, 3],
      );
      expect(claimed.unlocked, isTrue);
      expect(claimed.alreadyClaimed, isFalse);
      expect(claimed.bonusAwarded, CefrLevel.bonusForChest('A1'));
      expect(claimed.nextLevel, 'A2');

      final afterUser = (await db.collection('users').doc('u1').get()).data()!;
      expect(afterUser['level'], 'A2');
      expect(afterUser['points'], 100 + CefrLevel.bonusForChest('A1'));
      expect(afterUser['totalPoints'], 100 + CefrLevel.bonusForChest('A1'));
      expect(afterUser['claimedLevelChests'], contains('A1'));

      final lb = (await db.collection('leaderboard').doc('u1').get()).data()!;
      expect(lb['level'], 'A2');
      expect(lb['totalPoints'], 100 + CefrLevel.bonusForChest('A1'));

      // Re-opening A1 chest (even if level is ever re-checked) gives 0 duplicate bonus
      final progressStillThere = await db
          .collection('users')
          .doc('u1')
          .collection('unitProgress')
          .doc('1_A1')
          .get();
      expect(progressStillThere.exists, isTrue);

      final reclaimed = await service.claimChestAndLevelUp(
        currentLevel: 'A1',
        requiredTopicIds: [1, 2, 3],
      );
      expect(reclaimed.unlocked, isTrue);
      expect(reclaimed.alreadyClaimed, isTrue);
      expect(reclaimed.bonusAwarded, 0);
      expect((await db.collection('users').doc('u1').get()).data()?['totalPoints'],
          100 + CefrLevel.bonusForChest('A1'));
    });

    test('completing B2 chest grants graduation bonus and keeps level B2',
        () async {
      final db = FakeFirebaseFirestore();
      final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u2'), signedIn: true);
      await db.collection('users').doc('u2').set({
        'uid': 'u2',
        'name': 'B2 Grad',
        'level': 'B2',
        'points': 500,
        'totalPoints': 500,
        'dayStreak': 5,
      });
      await db
          .collection('users')
          .doc('u2')
          .collection('unitProgress')
          .doc('1_B2')
          .set({'topicId': 1, 'cefrLevel': 'B2', 'quizPassed': true});

      final service = LevelProgressionService(
        firestore: db,
        auth: auth,
        syncBackend: false,
      );
      final res = await service.claimChestAndLevelUp(
        currentLevel: 'B2',
        requiredTopicIds: [1],
      );
      expect(res.unlocked, isTrue);
      expect(res.nextLevel, isNull);
      expect(res.bonusAwarded, CefrLevel.bonusForChest('B2'));
      expect((await db.collection('users').doc('u2').get()).data()?['level'], 'B2');
    });
  });

  group('QuizService.buyHearts anti-overbuy guard', () {
    test('blocks packs exceeding missing hearts and avoids wasting points',
        () async {
      final db = FakeFirebaseFirestore();
      final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u3'), signedIn: true);
      await db.collection('users').doc('u3').set({
        'uid': 'u3',
        'hearts': 4,
        'points': 5000,
        'lastHeartUpdate': DateTime.now(),
      });

      final quiz = QuizService(firestore: db, auth: auth);

      final tooBig = await quiz.buyHearts(2500, 3);
      expect(tooBig, contains('thiếu 1 tim'));
      expect((await db.collection('users').doc('u3').get()).data()?['points'], 5000);

      final exact = await quiz.buyHearts(1000, 1);
      expect(exact, 'success');
      final after = (await db.collection('users').doc('u3').get()).data()!;
      expect(after['hearts'], 5);
      expect(after['points'], 4000);
      expect(after['lastHeartUpdate'], isNull);

      final alreadyFull = await quiz.buyHearts(1000, 1);
      expect(alreadyFull, contains('đầy'));
    });
  });

  group('AchievementService transactional claims', () {
    test('claims newly eligible achievements once without duplicating reward',
        () async {
      final db = FakeFirebaseFirestore();
      final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u4'), signedIn: true);
      final initialData = {
        'uid': 'u4',
        'name': 'Achiever',
        'dayStreak': 3,
        'points': 1000,
        'totalPoints': 1000,
        'learnedUnits': [1, 2, 3, 4, 5],
        'achievements': <String>[],
      };
      await db.collection('users').doc('u4').set(initialData);

      final service = AchievementService(firestore: db, auth: auth);
      expect(service.hasPendingAchievements(initialData), isTrue);

      final firstClaim = await service.checkAndClaimAchievements(initialData);
      expect(firstClaim, containsAll(['Khởi Động', 'Triệu Phú', 'Học Giả']));
      expect(firstClaim.length, 3);

      final afterFirst = (await db.collection('users').doc('u4').get()).data()!;
      expect(afterFirst['totalPoints'], 1000 + 3 * 500);
      expect((afterFirst['achievements'] as List).length, 3);

      // Calling again with stale initialData must NOT double-award thanks to transaction!
      final duplicateAttempt =
          await service.checkAndClaimAchievements(initialData);
      // Note: totalPoints is now 2500 -> unlocks rank_pro (+500) ONLY, never re-awards the first 3!
      expect(duplicateAttempt, ['Tinh Anh']);

      final afterSecond = (await db.collection('users').doc('u4').get()).data()!;
      expect(afterSecond['totalPoints'], 3000);
      expect((afterSecond['achievements'] as List).length, 4);

      // Third call with fresh data awards nothing
      final thirdAttempt = await service.checkAndClaimAchievements(afterSecond);
      expect(thirdAttempt, isEmpty);
    });
  });
}
