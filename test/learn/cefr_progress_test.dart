import 'package:flutter_test/flutter_test.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/features/learn/services/progress_service.dart';
import 'package:hisuesl/features/learn/services/quiz_service.dart';

void main() {
  test('canonical and old labels parse without guessing unknown levels', () {
    for (final level in CefrLevel.codes) {
      expect(CefrLevel.parse(' $level '), level);
      expect(CefrLevel.parse('Trình độ ($level)'), level);
    }
    for (final invalid in [null, 1, 'Chưa chọn', 'C1', 'A3', 'A1 hoặc B2']) {
      expect(CefrLevel.parse(invalid), isNull);
      expect(() => CefrLevel.require(invalid), throwsFormatException);
    }
    expect(CefrLevel.reviewLevels('B1'), ['A1', 'A2', 'B1']);
  });

  late FakeFirebaseFirestore db;
  late MockFirebaseAuth auth;
  late ProgressService progress;
  late QuizService quiz;
  setUp(() async {
    db = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(mockUser: MockUser(uid: 'learner'), signedIn: true);
    progress = ProgressService(firestore: db, userId: () => 'learner');
    quiz = QuizService(firestore: db, auth: auth);
    await db.collection('users').doc('learner').set({
      'level': 'Sơ cấp (A2)',
      'points': 0,
      'totalPoints': 0,
      'learnedUnits': [3],
    });
  });

  test('legacy completion never unlocks any CEFR lesson', () async {
    for (final level in CefrLevel.codes) {
      expect(await progress.watch(level).first, isEmpty);
    }
  });
  test('vocabulary completion is isolated by topic and level', () async {
    await progress.completeVocabulary(3, 'A2');
    final a2 = await progress.watch('A2').first;
    expect(a2[3]!.vocabularyCompleted, isTrue);
    expect(a2[3]!.quizPassed, isFalse);
    expect(a2.containsKey(4), isFalse);
    expect(await progress.watch('B1').first, isEmpty);
    expect(
        (await db.collection('users').doc('learner').get())
            .data()!['learnedUnits'],
        [3]);
  });
  test('quiz pass, best accuracy, and retry rewards are atomic and scoped',
      () async {
    await progress.completeVocabulary(3, 'A2');
    await quiz.finishQuiz(70, 3,
        level: 'A2',
        correctCount: 7,
        totalQuestions: 10,
        attemptId: 'a2-first');
    await quiz.finishQuiz(70, 3,
        level: 'A2',
        correctCount: 7,
        totalQuestions: 10,
        attemptId: 'a2-first');
    var user = (await db.collection('users').doc('learner').get()).data()!;
    expect(user['points'], 70);
    expect(user['totalPoints'], 70);
    expect(user['dayStreak'], 1);
    await quiz.finishQuiz(20, 3,
        level: 'A2',
        correctCount: 2,
        totalQuestions: 10,
        attemptId: 'a2-second');
    final row = (await db.doc('users/learner/unitProgress/3_A2').get()).data()!;
    expect(row['quizPassed'], isTrue);
    expect(row['vocabularyCompleted'], isTrue);
    expect(row['bestAccuracy'], 0.7);
    expect(row['lastAccuracy'], 0.2);
    expect(await progress.watch('B1').first, isEmpty);
    user = (await db.collection('users').doc('learner').get()).data()!;
    expect(user['points'], 90);
    expect(
        (await db.collection('users/learner/quizAttempts').get()).docs.length,
        2);
  });
  test('failing quiz does not mark a level as passed or vocabulary completed',
      () async {
    await quiz.finishQuiz(10, 1,
        level: 'B2', correctCount: 1, totalQuestions: 10, attemptId: 'failed');
    final state = (await progress.watch('B2').first)[1]!;
    expect(state.quizPassed, isFalse);
    expect(state.vocabularyCompleted, isFalse);
    await progress.completeVocabulary(1, 'B2');
    expect((await progress.watch('B2').first)[1]!.quizPassed, isFalse);
  });
  test('invalid results never write a progress record', () async {
    await expectLater(
        quiz.finishQuiz(0, 1,
            level: 'B2',
            correctCount: 0,
            totalQuestions: 0,
            attemptId: 'invalid'),
        throwsArgumentError);
    await expectLater(
        progress.completeVocabulary(0, 'A1'), throwsArgumentError);
    expect((await db.collection('users/learner/unitProgress').get()).docs,
        isEmpty);
  });
}
