import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/learn/models/topic_model.dart';
import 'package:hisuesl/features/learn/models/unit_progress.dart';
import 'package:hisuesl/features/learn/models/vocab_model.dart';
import 'package:hisuesl/features/learn/screens/learn_screen.dart';
import 'package:hisuesl/features/learn/services/level_progression_service.dart';
import 'package:hisuesl/features/learn/services/topic_service.dart';

TopicModel _fakeTopic(int id, String title, {int vocabCount = 2}) {
  return TopicModel(
    id: id,
    title: title,
    description: '',
    imagePath: 'assets/images/nonexistent.png',
    color: Colors.blue,
    cefrLevel: 'A1',
    vocabularyCount: vocabCount,
    questionCount: 10,
    vocabularies: List.generate(
      vocabCount,
      (i) => VocabModel(
        id: 'v_${id}_$i',
        word: 'word$i',
        pronunciation: '/wɜːd/',
        type: 'n',
        meaning: 'nghĩa $i',
        exampleSentence: 'Example $i',
        cefrLevel: 'A1',
      ),
    ),
  );
}

class _StubTopicService extends TopicService {
  _StubTopicService(this.topics);
  final List<TopicModel> topics;

  @override
  Future<List<TopicModel>> getTopics({
    required String level,
    bool withVocabulary = true,
  }) async =>
      topics;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Strict sequential progression 1B (LevelProgressionService)', () {
    final topics = [
      _fakeTopic(1, 'Chào hỏi'),
      _fakeTopic(2, 'Thời tiết'),
      _fakeTopic(3, 'Gia đình'),
      _fakeTopic(4, 'Mua sắm'),
      _fakeTopic(5, 'Đồ ăn'),
      _fakeTopic(6, 'Du lịch'),
      _fakeTopic(7, 'Công việc'),
    ];

    test('enforces Vocab 1 -> Quiz 1 -> Vocab 2 -> Quiz 2 strictly in order', () {
      // Fresh learner: only Unit 1 vocabulary is unlocked
      final p0 = <int, UnitProgress>{};
      expect(LevelProgressionService.isVocabularyUnlocked(topics, 0, p0), isTrue);
      expect(LevelProgressionService.isQuizUnlocked(topics, 0, p0), isFalse);
      expect(LevelProgressionService.isVocabularyUnlocked(topics, 1, p0), isFalse);
      expect(LevelProgressionService.isQuizUnlocked(topics, 1, p0), isFalse);

      // Completed Unit 1 vocab -> unlocks Unit 1 quiz, keeps Unit 2 vocab locked
      final p1 = {
        1: const UnitProgress(
          vocabularyCompleted: true,
          quizPassed: false,
        ),
      };
      expect(LevelProgressionService.isQuizUnlocked(topics, 0, p1), isTrue);
      expect(LevelProgressionService.isUnitCompleted(topics, 0, p1), isFalse);
      expect(LevelProgressionService.isVocabularyUnlocked(topics, 1, p1), isFalse);

      // Passed Unit 1 quiz -> unlocks Unit 2 vocab, keeps Unit 2 quiz & Unit 3 vocab locked
      final p2 = {
        1: const UnitProgress(
          vocabularyCompleted: true,
          quizPassed: true,
        ),
      };
      expect(LevelProgressionService.isUnitCompleted(topics, 0, p2), isTrue);
      expect(LevelProgressionService.isVocabularyUnlocked(topics, 1, p2), isTrue);
      expect(LevelProgressionService.isQuizUnlocked(topics, 1, p2), isFalse);
      expect(LevelProgressionService.isVocabularyUnlocked(topics, 2, p2), isFalse);
    });

    test('blocks skipped Unit 7 when Units 2..6 have not passed quiz (no path holes)', () {
      final skippedProgress = {
        1: const UnitProgress(
          vocabularyCompleted: true,
          quizPassed: true,
        ),
        7: const UnitProgress(
          vocabularyCompleted: true,
          quizPassed: true,
        ),
      };

      expect(LevelProgressionService.isVocabularyUnlocked(topics, 0, skippedProgress), isTrue);
      expect(LevelProgressionService.isUnitCompleted(topics, 0, skippedProgress), isTrue);
      expect(LevelProgressionService.isVocabularyUnlocked(topics, 1, skippedProgress), isTrue);
      expect(LevelProgressionService.isQuizUnlocked(topics, 1, skippedProgress), isFalse);

      // Unit 7 (index 6) must remain strictly locked because Unit 6 quiz is not passed!
      expect(LevelProgressionService.isVocabularyUnlocked(topics, 6, skippedProgress), isFalse);
      expect(LevelProgressionService.isQuizUnlocked(topics, 6, skippedProgress), isFalse);
      expect(LevelProgressionService.isUnitCompleted(topics, 6, skippedProgress), isFalse);
    });
  });

  group('LearnScreen sequential locking UI (1B)', () {
    testWidgets('locks Unit 2..3 until previous quiz passes and shows locked dialog on tap',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = FakeFirebaseFirestore();
      final auth = MockFirebaseAuth(
        mockUser: MockUser(uid: 'u_seq'),
        signedIn: true,
      );
      await db.collection('users').doc('u_seq').set({
        'uid': 'u_seq',
        'level': 'A1',
      });

      final stubTopics = [
        _fakeTopic(1, 'Chào hỏi', vocabCount: 10),
        _fakeTopic(2, 'Thời tiết', vocabCount: 12),
        _fakeTopic(3, 'Gia đình', vocabCount: 8),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: LearnScreen(
            firestore: db,
            auth: auth,
            topicService: _StubTopicService(stubTopics),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Unit 1 is open; Unit 2 & Unit 3 are locked
      expect(find.text('10 từ vựng'), findsOneWidget);
      expect(find.text('Cần đạt Unit 1'), findsOneWidget);
      expect(find.text('Cần đạt Unit 2'), findsOneWidget);

      // Tapping locked Unit 2 opens clear prerequisite dialog (no parentheses!)
      await tester.tap(find.text('Thời tiết'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa mở khóa'), findsOneWidget);
      expect(
        find.text(
          'Hoàn thành bài kiểm tra Unit 1 - Chào hỏi để mở từ vựng chủ đề này.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('ĐÃ HIỂU'));
      await tester.pumpAndSettle();

      // Complete Unit 1 vocab only -> shows "Đã học", Unit 2 STILL locked
      await db.doc('users/u_seq/unitProgress/1_A1').set({
        'topicId': 1,
        'cefrLevel': 'A1',
        'vocabularyCompleted': true,
        'quizPassed': false,
      });
      await tester.pumpAndSettle();
      expect(find.text('Đã học'), findsOneWidget);
      expect(find.text('Cần đạt Unit 1'), findsOneWidget);

      // Pass Unit 1 quiz -> Unit 1 becomes "Hoàn thành", Unit 2 unlocks ("12 từ vựng"), Unit 3 stays locked!
      await db.doc('users/u_seq/unitProgress/1_A1').update({
        'quizPassed': true,
      });
      await tester.pumpAndSettle();
      expect(find.text('Hoàn thành'), findsOneWidget);
      expect(find.text('12 từ vựng'), findsOneWidget);
      expect(find.text('Cần đạt Unit 2'), findsOneWidget);
      expect(find.textContaining('✓'), findsNothing);
    });
  });
}
