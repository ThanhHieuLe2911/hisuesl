import 'dart:math' as math;
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hisuesl/features/learn/models/question_model.dart';
import 'package:hisuesl/features/learn/models/topic_model.dart';
import 'package:hisuesl/features/learn/models/vocab_model.dart';
import 'package:hisuesl/features/learn/screens/flashcard_screen.dart';
import 'package:hisuesl/features/learn/screens/quiz_screen.dart';
import 'package:hisuesl/features/learn/services/question_service.dart';
import 'package:hisuesl/features/learn/services/quiz_service.dart';
import 'package:hisuesl/features/learn/services/topic_service.dart';
import 'package:hisuesl/features/learn/services/vocab_service.dart';
import 'package:hisuesl/features/speaking/models/speaking_models.dart';
import 'package:hisuesl/features/speaking/services/pronunciation_evaluator.dart';
import 'package:hisuesl/features/speaking/services/speech_service.dart';
import 'package:hisuesl/features/speaking/widgets/speaking_practice_card.dart';
import 'package:hisuesl/features/speaking/widgets/speaking_practice_sheet.dart';

class _FakeSpeechRecognizer implements SpeechRecognizerAdapter {
  final bool available;
  final String? scriptedResult;
  final List<String>? scriptedSequence;
  final String? scriptedError;
  int _callCount = 0;
  bool _listening = false;
  void Function(String errorMessage)? _onError;

  _FakeSpeechRecognizer({
    this.available = true,
    this.scriptedResult,
    this.scriptedSequence,
    this.scriptedError,
  });

  @override
  bool get isListening => _listening;

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String errorMessage)? onError,
  }) async {
    _onError = onError;
    return available;
  }

  @override
  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
    String localeId = 'en_US',
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    _listening = true;
    if (scriptedError != null) {
      _listening = false;
      _onError?.call(scriptedError!);
      return;
    }
    String? nextResult = scriptedResult;
    if (scriptedSequence != null && scriptedSequence!.isNotEmpty) {
      final idx = _callCount < scriptedSequence!.length
          ? _callCount
          : scriptedSequence!.length - 1;
      nextResult = scriptedSequence![idx];
    }
    _callCount++;
    if (nextResult != null) {
      _listening = false;
      onResult(nextResult, true);
    }
  }

  @override
  Future<void> stopListening() async {
    _listening = false;
  }

  @override
  Future<void> cancel() async {
    _listening = false;
  }
}

class _FakeQuestionService extends QuestionService {
  final List<QuestionModel> questions;
  _FakeQuestionService(this.questions);

  @override
  Future<List<QuestionModel>> getQuestionsByUnit(int unitId,
      {required String level}) async {
    return List<QuestionModel>.from(questions);
  }
}

class _FakeTopicService extends TopicService {
  final List<VocabModel> vocabs;
  _FakeTopicService(this.vocabs);

  @override
  Future<List<VocabModel>> getVocabulariesByUnit(int unitId,
      {String? level}) async {
    return List<VocabModel>.from(vocabs);
  }
}

class _FakeQuizService extends QuizService {
  int deductHeartCalls = 0;
  List<Map<String, dynamic>>? lastSubmittedAnswers;

  _FakeQuizService({required super.firestore, required super.auth})
      : super(syncBackend: false);

  @override
  Future<bool> checkHeartAvailability() async => true;

  @override
  Future<void> deductHeart() async {
    deductHeartCalls++;
  }

  @override
  Future<QuizCheckResult> checkAnswer(String questionId, dynamic answer) async {
    final isCorrect = answer == 'Xin chào';
    return QuizCheckResult(
      questionId: questionId,
      isCorrect: isCorrect,
      correctAnswer: 'Xin chào',
      displayAnswer: 'Xin chào',
      explanation: '"Hello" có nghĩa là "Xin chào".',
    );
  }

  @override
  Future<QuizSubmitResult> finishQuiz(
    int pointsEarned,
    int unitId, {
    required String level,
    required int correctCount,
    required int totalQuestions,
    required String attemptId,
    List<Map<String, dynamic>>? submittedAnswers,
  }) async {
    lastSubmittedAnswers = submittedAnswers;
    final acc = totalQuestions > 0 ? correctCount / totalQuestions : 0.0;
    return QuizSubmitResult(
      correctCount: correctCount,
      totalQuestions: totalQuestions,
      accuracy: acc,
      passed: acc >= 0.7,
      pointsEarned: pointsEarned,
      maxStreak: correctCount,
    );
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('PronunciationEvaluator', () {
    test('scores exact match 100% ignoring case and punctuation', () {
      final res = PronunciationEvaluator.evaluate(
        targetText: 'Let me introduce myself!',
        spokenText: 'let me introduce myself',
      );
      expect(res.passed, isTrue);
      expect(res.percentage, 100);
      expect(res.matchedWords, 4);
      expect(res.totalWords, 4);
      expect(res.wordResults.every((w) => w.isMatched), isTrue);
    });

    test('normalizes contractions and spoken numbers seamlessly', () {
      final res = PronunciationEvaluator.evaluate(
        targetText: "I'm 2 years old, don't worry!",
        spokenText: 'I am two years old do not worry',
      );
      expect(res.passed, isTrue);
      expect(res.percentage, 100);
      expect(res.wordResults.every((w) => w.isMatched), isTrue);
    });

    test('uses DP alignment so one skipped word does not break remaining words',
        () {
      final res = PronunciationEvaluator.evaluate(
        targetText: 'Let me introduce myself.',
        spokenText: 'Let introduce myself',
      );
      expect(res.wordResults.length, 4);
      expect(res.wordResults[0].isMatched, isTrue); // Let
      expect(res.wordResults[1].isMatched, isFalse); // me (skipped)
      expect(res.wordResults[2].isMatched, isTrue); // introduce
      expect(res.wordResults[3].isMatched, isTrue); // myself.
      expect(res.percentage, 75);
      expect(res.passed, isTrue);
    });

    test('fails below 75% threshold and marks mismatched words red', () {
      final res = PronunciationEvaluator.evaluate(
        targetText: 'Let me introduce myself.',
        spokenText: 'Let hello',
      );
      expect(res.passed, isFalse);
      expect(res.percentage, 25);
      expect(res.matchedWords, 1);
      expect(res.wordResults[0].isMatched, isTrue);
      expect(res.wordResults[1].isMatched, isFalse);
      expect(res.wordResults[2].isMatched, isFalse);
      expect(res.wordResults[3].isMatched, isFalse);
    });

    test('supports fuzzy Levenshtein for longer words while keeping short words strict',
        () {
      final fuzzyPass = PronunciationEvaluator.evaluate(
        targetText: 'reliable',
        spokenText: 'relyable',
      );
      expect(fuzzyPass.passed, isTrue);
      expect(fuzzyPass.percentage, greaterThanOrEqualTo(85));

      final shortStrictFail = PronunciationEvaluator.evaluate(
        targetText: 'is',
        spokenText: 'in',
      );
      expect(shortStrictFail.passed, isFalse);
      expect(shortStrictFail.wordResults.first.isMatched, isFalse);
    });

    test('handles empty transcript gracefully', () {
      final res = PronunciationEvaluator.evaluate(
        targetText: 'Good morning',
        spokenText: '   ',
      );
      expect(res.passed, isFalse);
      expect(res.percentage, 0);
      expect(res.feedbackLabel, contains('Micro'));
    });

    test('builds clean challenges from vocabulary list', () {
      final vocabs = [
        VocabModel(
          id: 'v1_A1_01',
          word: 'Introduce',
          meaning: 'Giới thiệu',
          pronunciation: '/ˌɪntrəˈdjuːs/',
          type: 'verb',
          exampleSentence: 'Let me introduce myself.',
          cefrLevel: 'A1',
        ),
        VocabModel(
          id: 'v1_A1_02',
          word: 'Surname',
          meaning: 'Họ',
          pronunciation: '/ˈsɜːneɪm/',
          type: 'noun',
          exampleSentence: 'Fill in ___ here',
          cefrLevel: 'A1',
        ),
      ];

      final challenges = PronunciationEvaluator.buildChallengesFromVocab(
        vocabs,
        maxCount: 2,
        random: math.Random(42),
      );
      expect(challenges.length, 2);
      expect(challenges.any((c) => c.isSentence && c.id == 'ss_v1_A1_01'), isTrue);
      expect(challenges.any((c) => !c.isSentence && c.id == 'sw_v1_A1_02'), isTrue);
      expect(challenges.every((c) => !c.targetText.contains('___')), isTrue);
    });
  });

  group('DeviceSpeechRecognizerAdapter error messages', () {
    test('maps technical STT codes to friendly Vietnamese copy', () {
      expect(
        DeviceSpeechRecognizerAdapter.friendlyErrorMessage('error_permission'),
        contains('quyền Micro'),
      );
      expect(
        DeviceSpeechRecognizerAdapter.friendlyErrorMessage('error_no_match'),
        contains('Chưa nghe rõ'),
      );
      expect(
        DeviceSpeechRecognizerAdapter.friendlyErrorMessage('error_network'),
        contains('kết nối'),
      );
    });
  });

  group('Speaking UI Widget Tests (360px)', () {
    testWidgets(
        'SpeakingPracticeCard highlights words and reports pass on >=75%',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      PronunciationEvaluation? capturedEval;
      final fakeRec = _FakeSpeechRecognizer(
        scriptedResult: 'Let me introduce myself',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: SpeakingPracticeCard(
                challenge: const SpeakingChallenge(
                  id: 'c1',
                  targetText: 'Let me introduce myself.',
                  pronunciation: '/ˌɪntrəˈdjuːs/',
                  meaning: 'Giới thiệu bản thân',
                  isSentence: true,
                ),
                recognizer: fakeRec,
                onSpeakSample: (_, {bool slow = false}) async {},
                onEvaluated: (e) => capturedEval = e,
                onSkip: () {},
                showSkipButton: true,
                showNoHeartLossBadge: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Đọc sai không mất tim'), findsOneWidget);
      expect(find.text('Hiện chưa tiện nói (Bỏ qua)'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(capturedEval?.passed, isTrue);
      expect(capturedEval?.percentage, 100);
      expect(find.text('Đạt • 100%'), findsOneWidget);
      // Sau khi đạt không còn cần hiện nút bỏ qua
      expect(find.text('Hiện chưa tiện nói (Bỏ qua)'), findsNothing);
    });

    testWidgets(
        'SpeakingPracticeCard shows concise percentage without 75% threshold clutter on failure',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: SpeakingPracticeCard(
                challenge: const SpeakingChallenge(
                  id: 'sw_v1_A1_01',
                  targetText: 'background',
                  pronunciation: '/ˈbækɡraʊnd/',
                  meaning: 'hoàn cảnh; xuất thân',
                  isSentence: false,
                ),
                recognizer: _FakeSpeechRecognizer(scriptedResult: 'but like I'),
                onSpeakSample: (_, {bool slow = false}) async {},
                onSkip: () {},
                showSkipButton: true,
                maxAttempts: 2,
                attemptsUsed: 1,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Còn 1 lần thử'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Chưa đạt •'), findsOneWidget);
      expect(find.textContaining('Cần từ 75%'), findsNothing);
      expect(find.textContaining('75%'), findsNothing);
    });

    testWidgets(
        'SpeakingPracticeCard allows skip on low score or unavailable mic without crashing',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      bool skipped = false;
      final unavailableRec = _FakeSpeechRecognizer(available: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: SpeakingPracticeCard(
                challenge: const SpeakingChallenge(
                  id: 'c2',
                  targetText: 'Good morning',
                  meaning: 'Chào buổi sáng',
                  isSentence: false,
                ),
                recognizer: unavailableRec,
                onSpeakSample: (_, {bool slow = false}) async {},
                onSkip: () => skipped = true,
                showSkipButton: true,
                showNoHeartLossBadge: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('nhận diện giọng nói'), findsOneWidget);

      final skipFinder = find.text('Hiện chưa tiện nói (Bỏ qua)');
      await tester.ensureVisible(skipFinder);
      await tester.pumpAndSettle();
      await tester.tap(skipFinder);
      await tester.pumpAndSettle();
      expect(skipped, isTrue);
    });

    testWidgets(
        'SpeakingPracticeCard displays friendly message on runtime speech error',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final errRec = _FakeSpeechRecognizer(
        scriptedError:
            DeviceSpeechRecognizerAdapter.friendlyErrorMessage('error_no_match'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: SpeakingPracticeCard(
                challenge: const SpeakingChallenge(
                  id: 'c3',
                  targetText: 'Good morning',
                  isSentence: false,
                ),
                recognizer: errRec,
                onSpeakSample: (_, {bool slow = false}) async {},
                onSkip: () {},
                showSkipButton: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Chưa nghe rõ giọng bạn'), findsOneWidget);
    });

    testWidgets(
        'SpeakingPracticeSheet switches between word and example sentence at 360px',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final vocab = VocabModel(
        id: 'v1_A1_01',
        word: 'Introduce',
        meaning: 'Giới thiệu',
        pronunciation: '/ˌɪntrəˈdjuːs/',
        type: 'verb',
        exampleSentence: 'Let me introduce myself.',
        cefrLevel: 'A1',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SpeakingPracticeSheet(
                vocab: vocab,
                recognizer: _FakeSpeechRecognizer(scriptedResult: 'Introduce'),
                onSpeakSample: (_, {bool slow = false}) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Tập đọc phát âm'), findsOneWidget);
      expect(find.text('Đọc từ vựng'), findsOneWidget);
      expect(find.text('Đọc câu ví dụ'), findsOneWidget);
      expect(find.text('Introduce'), findsOneWidget);

      await tester.tap(find.text('Đọc câu ví dụ'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Let me introduce myself.'), findsOneWidget);
    });

    testWidgets(
        'FlashcardScreen keeps long single words like Appointment on 1 line with zero overflow at 360x640',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_fc'), signedIn: true);

      final topic = TopicModel(
        id: 3,
        title: 'Thời gian',
        description: 'Từ vựng chủ đề Thời gian',
        imagePath: 'assets/icons/clock.png',
        color: Colors.blue,
        cefrLevel: 'B1',
        vocabularies: [
          VocabModel(
            id: 'v3_B1_01',
            word: 'Appointment',
            meaning: 'Cuộc hẹn đã lên lịch trước',
            pronunciation: '/əˈpɔɪntmənt/',
            type: 'noun',
            exampleSentence: 'I have an important appointment at three o clock.',
            cefrLevel: 'B1',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: FlashcardScreen(
            topic: topic,
            vocabService: VocabService(firestore: db, auth: auth),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final wordText = tester.widget<Text>(find.text('Appointment'));
      expect(wordText.maxLines, 1);
      expect(find.text('Nghe mẫu'), findsOneWidget);
      expect(find.text('Tập đọc'), findsOneWidget);
      expect(find.text('Chạm để lật'), findsOneWidget);
    });

    testWidgets(
        'QuizScreen limits speaking to 2 tries, deducts 1 heart on 2nd fail, and queues mistake',
        (tester) async {
      SharedPreferences.setMockInitialValues({'isSoundEnabled': false});
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_qz'), signedIn: true);
      await db.collection('users').doc('u_qz').set({'hearts': 5});

      final fakeQuiz = _FakeQuizService(firestore: db, auth: auth);
      final fakeQ = _FakeQuestionService([
        QuestionModel(
          id: 'q1_A1_01',
          unitId: 1,
          cefrLevel: 'A1',
          type: QuestionType.multipleChoice,
          questionText: 'Nghĩa của "Hello" là gì?',
          options: const ['Xin chào', 'Tạm biệt'],
        ),
      ]);
      final fakeTopic = _FakeTopicService([
        VocabModel(
          id: 'v1_A1_01',
          word: 'background',
          meaning: 'hoàn cảnh',
          pronunciation: '/ˈbækɡraʊnd/',
          type: 'noun',
          exampleSentence: '',
          cefrLevel: 'A1',
        ),
      ]);
      final fakeSpeech = _FakeSpeechRecognizer(
        scriptedSequence: ['but like I', 'wrong again'],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: QuizScreen(
            unitId: 1,
            level: 'A1',
            quizService: fakeQuiz,
            questionService: fakeQ,
            topicService: fakeTopic,
            speechRecognizer: fakeSpeech,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: regular question -> answer correctly to reach Speaking step
      await tester.tap(find.text('Xin chào'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('KIỂM TRA'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TIẾP TỤC'));
      await tester.pumpAndSettle();

      // Step 2: Speaking step (max 2 attempts)
      expect(tester.takeException(), isNull);
      expect(find.text('Tối đa 2 lần thử'), findsOneWidget);
      expect(find.text('Hiện chưa tiện nói (Bỏ qua)'), findsOneWidget);

      // Attempt 1 fail -> 1 try left, no heart lost yet, concise percentage without 75% text
      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(fakeQuiz.deductHeartCalls, 0);
      expect(find.text('Còn 1 lần thử'), findsOneWidget);
      expect(find.textContaining('Chưa đạt •'), findsOneWidget);
      expect(find.textContaining('75%'), findsNothing);
      expect(find.text('Chưa đọc được (Tính sai & tiếp tục)'), findsOneWidget);

      // Attempt 2 fail -> counts as wrong, deducts 1 heart, opens result sheet
      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(fakeQuiz.deductHeartCalls, 1);
      expect(find.text('Chưa đạt phát âm!'), findsOneWidget);

      // Continue finishes quiz & submits failed speaking item
      await tester.tap(find.text('TIẾP TỤC').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('XEM LẠI LỖI SAI (1)'), findsOneWidget);
      expect(
        fakeQuiz.lastSubmittedAnswers?.any(
          (a) => a['question_id'] == 'sw_v1_A1_01' && a['skipped'] != true,
        ),
        isTrue,
      );
    });

    testWidgets(
        'QuizScreen quiet-room skip does not deduct heart but saves speaking word for review',
        (tester) async {
      SharedPreferences.setMockInitialValues({'isSoundEnabled': false});
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_qz2'), signedIn: true);
      await db.collection('users').doc('u_qz2').set({'hearts': 5});

      final fakeQuiz = _FakeQuizService(firestore: db, auth: auth);
      final fakeQ = _FakeQuestionService([
        QuestionModel(
          id: 'q1_A1_01',
          unitId: 1,
          cefrLevel: 'A1',
          type: QuestionType.multipleChoice,
          questionText: 'Nghĩa của "Hello" là gì?',
          options: const ['Xin chào', 'Tạm biệt'],
        ),
      ]);
      final fakeTopic = _FakeTopicService([
        VocabModel(
          id: 'v1_A1_01',
          word: 'background',
          meaning: 'hoàn cảnh',
          pronunciation: '/ˈbækɡraʊnd/',
          type: 'noun',
          exampleSentence: '',
          cefrLevel: 'A1',
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: QuizScreen(
            unitId: 1,
            level: 'A1',
            quizService: fakeQuiz,
            questionService: fakeQ,
            topicService: fakeTopic,
            speechRecognizer: _FakeSpeechRecognizer(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Xin chào'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('KIỂM TRA'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TIẾP TỤC'));
      await tester.pumpAndSettle();

      // Tap quiet-room skip at 0 tries
      final skipFinder = find.text('Hiện chưa tiện nói (Bỏ qua)');
      await tester.ensureVisible(skipFinder);
      await tester.pumpAndSettle();
      await tester.tap(skipFinder);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(fakeQuiz.deductHeartCalls, 0);
      expect(find.text('XEM CÂU CẦN ÔN (1)'), findsOneWidget);
      expect(
        fakeQuiz.lastSubmittedAnswers?.any(
          (a) => a['question_id'] == 'sw_v1_A1_01' && a['skipped'] == true,
        ),
        isTrue,
      );
    });

    testWidgets(
        'SpeakingPracticeCard counts Android multi-callback burst (notListening + duplicate final + done) as ONLY 1 attempt',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      int evaluatedCalls = 0;
      final burstRecognizer = _AndroidBurstSpeechRecognizer();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SpeakingPracticeCard(
                challenge: const SpeakingChallenge(
                  id: 'sw_burst',
                  targetText: 'appointment',
                  meaning: 'cuộc hẹn',
                  pronunciation: '/əˈpɔɪntmənt/',
                ),
                recognizer: burstRecognizer,
                maxAttempts: 2,
                attemptsUsed: 0,
                onEvaluated: (_) => evaluatedCalls++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // One single tap on Mic triggers partial -> notListening -> final -> duplicate final -> done
      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pumpAndSettle();

      expect(evaluatedCalls, 1);
    });
  });
}

class _AndroidBurstSpeechRecognizer implements SpeechRecognizerAdapter {
  void Function(String status)? _onStatus;
  bool _listening = false;

  @override
  bool get isListening => _listening;

  @override
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String errorMessage)? onError,
  }) async {
    _onStatus = onStatus;
    return true;
  }

  @override
  Future<void> startListening({
    required void Function(String recognizedWords, bool isFinal) onResult,
    String localeId = 'en_US',
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    _listening = true;
    // Simulates real Android speech_to_text callback storm on 1 single utterance
    onResult('wrong', false);
    _listening = false;
    _onStatus?.call('notListening');
    onResult('wrong word', true);
    onResult('wrong word', true); // duplicate final
    _onStatus?.call('done');
  }

  @override
  Future<void> stopListening() async {
    _listening = false;
  }

  @override
  Future<void> cancel() async {
    _listening = false;
  }
}
