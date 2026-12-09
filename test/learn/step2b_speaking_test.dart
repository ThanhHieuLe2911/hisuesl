import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/learn/models/vocab_model.dart';
import 'package:hisuesl/features/speaking/models/speaking_models.dart';
import 'package:hisuesl/features/speaking/services/pronunciation_evaluator.dart';
import 'package:hisuesl/features/speaking/services/speech_service.dart';
import 'package:hisuesl/features/speaking/widgets/speaking_practice_card.dart';
import 'package:hisuesl/features/speaking/widgets/speaking_practice_sheet.dart';

class _FakeSpeechRecognizer implements SpeechRecognizerAdapter {
  final bool available;
  final String? scriptedResult;
  final String? scriptedError;
  bool _listening = false;
  void Function(String errorMessage)? _onError;

  _FakeSpeechRecognizer({
    this.available = true,
    this.scriptedResult,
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
    if (scriptedResult != null) {
      _listening = false;
      onResult(scriptedResult!, true);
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
      expect(challenges.any((c) => c.isSentence), isTrue);
      expect(challenges.any((c) => !c.isSentence), isTrue);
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
      expect(find.textContaining('Đạt • 100%'), findsOneWidget);
      // Sau khi đạt không còn cần hiện nút bỏ qua
      expect(find.text('Hiện chưa tiện nói (Bỏ qua)'), findsNothing);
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
  });
}
