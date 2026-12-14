import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart'; // [MỚI] Import để đọc cài đặt âm thanh
import '../../../core/constants/app_colors.dart';
import '../models/question_model.dart';
import '../models/vocab_model.dart';
import '../services/question_service.dart';
import '../services/quiz_service.dart';
import '../services/topic_service.dart';
import '../../home/widgets/heart_shop_sheet.dart';
import '../../speaking/models/speaking_models.dart';
import '../../speaking/services/pronunciation_evaluator.dart';
import '../../speaking/services/speech_service.dart';
import '../../speaking/widgets/speaking_practice_card.dart';
import '../../../core/services/sound_service.dart';
import '../../../widgets/ipa_text.dart';

class _QuizStep {
  final QuestionModel? question;
  final SpeakingChallenge? speaking;

  const _QuizStep.question(this.question) : speaking = null;
  const _QuizStep.speaking(this.speaking) : question = null;

  bool get isSpeaking => speaking != null;
}

class QuizScreen extends StatefulWidget {
  final int unitId;
  final String level;
  final QuizService? quizService;
  final QuestionService? questionService;
  final TopicService? topicService;
  final SpeechRecognizerAdapter? speechRecognizer;

  const QuizScreen({
    super.key,
    required this.unitId,
    required this.level,
    this.quizService,
    this.questionService,
    this.topicService,
    this.speechRecognizer,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late final QuizService _quizService = widget.quizService ?? QuizService();
  late final QuestionService _questionService =
      widget.questionService ?? QuestionService();
  late final TopicService _topicService = widget.topicService ?? TopicService();
  final FlutterTts _flutterTts = FlutterTts();
  final SoundService _soundService = SoundService();

  List<QuestionModel> _questions = [];
  List<_QuizStep> _steps = [];
  bool _isLoading = true;
  bool _outOfHeartsOnEntry = false;
  String? _loadError;

  static const int _maxSpeakingAttempts = 2;

  int _currentQuestionIndex = 0;
  int _hearts = 0;
  int _score = 0;
  int _correctCount = 0;
  int _gradedTotalCount = 0;
  bool _quizPassed = false;
  int _speakingTotalCount = 0;
  int _speakingPassedCount = 0;
  int _speakingFailedCount = 0;
  int _speakingSkippedCount = 0;
  int _speakingAttemptsUsed = 0;
  bool _speakingStepResolved = false;
  bool _speakingPassedForStep = false;
  PronunciationEvaluation? _lastSpeakingEval;
  bool _savingResult = false;
  bool _checkingAnswer = false;
  bool _forfeitRecorded = false;
  late final String _attemptId = _quizService.generateAttemptId();
  int _streak = 0;
  int _maxStreak = 0;

  int? _pendingStreakMilestone;

  List<Map<String, dynamic>> _wrongAnswers = [];
  final List<Map<String, dynamic>> _submittedAnswers = [];

  bool _isChecked = false;
  dynamic _selectedAnswer;
  final TextEditingController _typeController = TextEditingController();
  List<String> _arrangeAvailableWords = [];
  List<String> _arrangeSelectedWords = [];

  @override
  void initState() {
    super.initState();
    _loadQuizData();
    _initTts();
  }

  @override
  void dispose() {
    _flutterTts.stop();
    _typeController.dispose();
    super.dispose();
  }

  void _initTts() async {
    try {
      await _flutterTts.setLanguage("en-US");
      await _flutterTts.setSpeechRate(0.5);
    } catch (_) {}
  }

  void _speak(String text) {
    try {
      _flutterTts.setSpeechRate(0.5);
      _flutterTts.speak(text);
    } catch (_) {}
  }

  Future<void> _speakWithRate(String text, {bool slow = false}) async {
    try {
      await _flutterTts.stop();
      await _flutterTts.setLanguage("en-US");
      await _flutterTts.setSpeechRate(slow ? 0.34 : 0.48);
      await _flutterTts.speak(text);
    } catch (_) {}
  }

  List<_QuizStep> _buildInterleavedSteps(
    List<QuestionModel> questions,
    List<SpeakingChallenge> speakingChallenges,
  ) {
    final steps = questions.map(_QuizStep.question).toList();
    if (speakingChallenges.isEmpty || steps.isEmpty) return steps;

    if (speakingChallenges.length >= 2 && steps.length >= 6) {
      steps.insert(3, _QuizStep.speaking(speakingChallenges[0]));
      final secondPos = (steps.length - 2).clamp(5, steps.length);
      steps.insert(secondPos, _QuizStep.speaking(speakingChallenges[1]));
    } else {
      final midPos = (steps.length ~/ 2).clamp(1, steps.length);
      steps.insert(midPos, _QuizStep.speaking(speakingChallenges[0]));
    }
    return steps;
  }

  Future<void> _loadQuizData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _outOfHeartsOnEntry = false;
      _loadError = null;
    });
    try {
      final canPlay = await _quizService.checkHeartAvailability();
      await _refreshHeartData();
      if (!mounted) return;
      if (!canPlay) {
        setState(() {
          _isLoading = false;
          _outOfHeartsOnEntry = true;
        });
        _showOutOfHeartsDialog(onEntry: true);
        return;
      }
      final questionsFuture = _questionService.getQuestionsByUnit(
          widget.unitId,
          level: widget.level);
      final vocabsFuture = _topicService
          .getVocabulariesByUnit(widget.unitId, level: widget.level)
          .catchError((_) => <VocabModel>[]);
      final questions = await questionsFuture;
      final vocabs = await vocabsFuture;
      final speakingChallenges = vocabs.isNotEmpty
          ? PronunciationEvaluator.buildChallengesFromVocab(
              vocabs,
              maxCount: 2,
            )
          : const <SpeakingChallenge>[];
      if (!mounted) return;
      questions.shuffle();
      final selectedQuestions = questions.take(10).toList();
      final steps = _buildInterleavedSteps(selectedQuestions, speakingChallenges);
      final speakingCount = steps.where((s) => s.isSpeaking).length;
      setState(() {
        _questions = selectedQuestions;
        _steps = steps;
        _currentQuestionIndex = 0;
        _submittedAnswers.clear();
        _wrongAnswers = [];
        _score = 0;
        _correctCount = 0;
        _gradedTotalCount = 0;
        _quizPassed = false;
        _speakingTotalCount = speakingCount;
        _speakingPassedCount = 0;
        _speakingFailedCount = 0;
        _speakingSkippedCount = 0;
        _speakingAttemptsUsed = 0;
        _speakingStepResolved = false;
        _speakingPassedForStep = false;
        _lastSpeakingEval = null;
        _streak = 0;
        _maxStreak = 0;
        _isLoading = false;
      });
      if (_steps.isNotEmpty) _setupCurrentQuestion();
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError =
              'Không tải được câu hỏi. Kiểm tra kết nối backend và thử lại.';
        });
      }
    }
  }

  Future<void> _refreshHeartData() async {
    final hearts = await _quizService.getCurrentHearts();
    if (hearts != null && mounted) {
      setState(() {
        _hearts = hearts;
      });
    }
  }

  void _setupCurrentQuestion() {
    if (_steps.isEmpty) return;

    final step = _steps[_currentQuestionIndex];
    _isChecked = false;
    _speakingAttemptsUsed = 0;
    _speakingStepResolved = false;
    _speakingPassedForStep = false;
    _lastSpeakingEval = null;
    _selectedAnswer = null;
    _pendingStreakMilestone = null;
    _typeController.clear();

    final q = step.question;
    if (q == null) return;

    if (q.type == QuestionType.arrange) {
      _arrangeSelectedWords = [];
      _arrangeAvailableWords = List<String>.from(q.options ?? []);
      _arrangeAvailableWords.shuffle();
    } else if (q.type == QuestionType.listening) {
      _speak(q.questionText);
    }
  }

  String _buildSpeakingExplanation(SpeakingChallenge challenge) {
    final ipa = challenge.pronunciation?.trim() ?? '';
    final meaning = challenge.meaning?.trim() ?? '';
    final ipaText = ipa.isNotEmpty ? ' ($ipa)' : '';
    if (meaning.isNotEmpty) {
      return '${challenge.focusWord ?? challenge.targetText}$ipaText: $meaning.';
    }
    return ipa.isNotEmpty ? 'Phiên âm chuẩn: $ipa.' : '';
  }

  Future<void> _onSpeakingEvaluated(PronunciationEvaluation eval) async {
    if (_speakingStepResolved) return;
    final challenge = _steps[_currentQuestionIndex].speaking;
    if (challenge == null) return;

    if (_hearts <= 0) {
      _showOutOfHeartsDialog();
      return;
    }

    if (eval.passed) {
      _submittedAnswers.add({
        'question_id': challenge.id,
        'answer': eval.spokenText,
      });

      setState(() {
        _speakingStepResolved = true;
        _speakingPassedForStep = true;
        _speakingPassedCount++;
        _gradedTotalCount++;
        _correctCount++;
        _streak++;
        if (_streak > _maxStreak) _maxStreak = _streak;

        int multiplier = 1;
        if (_streak >= 10) {
          multiplier = 10;
        } else if (_streak >= 5) {
          multiplier = 5;
        } else if (_streak >= 3) {
          multiplier = 3;
        }
        _score += 10 * multiplier;

        if (_streak == 3 || _streak == 5 || _streak == 10) {
          _pendingStreakMilestone = _streak;
        }
      });

      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('isSoundEnabled') ?? true) {
          _soundService.playCorrect();
        }
      } catch (_) {}

      if (!mounted) return;
      _showResultSheet(
        true,
        "Phát âm chuẩn!",
        "${challenge.targetText} (${eval.percentage}%)",
        explanation: _buildSpeakingExplanation(challenge),
      );
      return;
    }

    // Phát âm chưa đạt: tăng số lượt đã thử (tối đa 2 lượt)
    final nextAttempts = _speakingAttemptsUsed + 1;
    setState(() {
      _speakingAttemptsUsed = nextAttempts;
      _lastSpeakingEval = eval;
    });

    if (nextAttempts >= _maxSpeakingAttempts) {
      await _finalizeSpeakingFailure(challenge, eval);
    }
  }

  Future<void> _finalizeSpeakingFailure(
    SpeakingChallenge challenge,
    PronunciationEvaluation? eval,
  ) async {
    if (_speakingStepResolved) return;
    final explanation = _buildSpeakingExplanation(challenge);
    final spoken = eval?.spokenText.trim() ?? '';
    final spokenDisplay = spoken.isNotEmpty
        ? '"$spoken" (${eval!.percentage}%)'
        : 'Chưa phát âm đạt';

    _submittedAnswers.add({
      'question_id': challenge.id,
      'answer': spoken,
    });

    setState(() {
      _speakingStepResolved = true;
      _speakingPassedForStep = false;
      _speakingFailedCount++;
      _gradedTotalCount++;
      _streak = 0;
      if (_hearts > 0) {
        _hearts--;
      }
      _wrongAnswers.add({
        'question': challenge.isSentence
            ? 'Đọc câu: ${challenge.targetText}'
            : 'Đọc từ: ${challenge.targetText}',
        'userAnswer': spokenDisplay,
        'correctAnswer': challenge.pronunciation != null
            ? '${challenge.targetText} ${challenge.pronunciation}'
            : challenge.targetText,
        'explanation': explanation,
        'isSpeaking': true,
        'isSkippedSpeaking': false,
      });
    });

    try {
      await _quizService.deductHeart();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Chưa đồng bộ được tim. Kiểm tra kết nối.')));
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('isSoundEnabled') ?? true) {
        _soundService.playWrong();
      }
    } catch (_) {}

    if (!mounted) return;
    final sheetExplanation = explanation.isNotEmpty
        ? '$explanation Đã lưu vào mục Ôn lại câu sai.'
        : 'Đã lưu từ/câu này vào mục Ôn lại câu sai để bạn luyện lại.';
    _showResultSheet(
      false,
      "Chưa đạt phát âm!",
      "Cần đọc: ${challenge.targetText}",
      explanation: sheetExplanation,
    );
  }

  Future<void> _skipSpeakingStep() async {
    if (_speakingStepResolved) return;
    final challenge = _steps[_currentQuestionIndex].speaking;
    if (challenge == null) return;

    // Nếu đã thử đọc và chưa đạt lần 1 mà bấm bỏ qua -> tính sai, trừ 1 tim & lưu ôn lại
    if (_speakingAttemptsUsed > 0) {
      await _finalizeSpeakingFailure(challenge, _lastSpeakingEval);
      return;
    }

    // Chưa tiện nói (chưa bấm đọc lần nào) -> không trừ tim, không trừ điểm,
    // nhưng vẫn lưu vào danh sách cần ôn phát âm sau khi kết thúc bài kiểm tra.
    _submittedAnswers.add({
      'question_id': challenge.id,
      'answer': '',
      'skipped': true,
    });

    setState(() {
      _speakingStepResolved = true;
      _speakingSkippedCount++;
      _wrongAnswers.add({
        'question': challenge.isSentence
            ? 'Đọc câu: ${challenge.targetText}'
            : 'Đọc từ: ${challenge.targetText}',
        'userAnswer': 'Chưa tiện nói (Đã bỏ qua)',
        'correctAnswer': challenge.pronunciation != null
            ? '${challenge.targetText} ${challenge.pronunciation}'
            : challenge.targetText,
        'explanation': _buildSpeakingExplanation(challenge),
        'isSpeaking': true,
        'isSkippedSpeaking': true,
      });
    });

    _moveToNextQuestion();
  }

  // --- CHẤM ĐÁP ÁN QUA SERVER (POST /api/quiz/check) ---
  Future<void> _checkAnswer() async {
    if (_checkingAnswer || _isChecked) return;
    final currentQ = _steps[_currentQuestionIndex].question;
    if (currentQ == null) return;
    if (_selectedAnswer == null &&
        _typeController.text.trim().isEmpty &&
        _arrangeSelectedWords.isEmpty) return;

    if (_hearts <= 0) {
      _showOutOfHeartsDialog();
      return;
    }

    setState(() => _checkingAnswer = true);

    dynamic rawAnswer;
    String userAnswerText;
    if (currentQ.type == QuestionType.arrange) {
      rawAnswer = List<String>.from(_arrangeSelectedWords);
      userAnswerText = _arrangeSelectedWords.join(" ");
    } else if (currentQ.type == QuestionType.typing) {
      rawAnswer = _typeController.text.trim();
      userAnswerText = _typeController.text.trim();
    } else {
      rawAnswer = _selectedAnswer?.toString() ?? "";
      userAnswerText = _selectedAnswer?.toString() ?? "Chưa chọn";
    }

    QuizCheckResult checkResult;
    try {
      checkResult = await _quizService.checkAnswer(currentQ.id, rawAnswer);
    } catch (e) {
      if (mounted) {
        setState(() => _checkingAnswer = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ));
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final bool isSoundEnabled = prefs.getBool('isSoundEnabled') ?? true;
    final bool isCorrect = checkResult.isCorrect;

    _submittedAnswers.add({
      'question_id': currentQ.id,
      'answer': rawAnswer,
    });

    setState(() {
      _isChecked = true;
      _checkingAnswer = false;
      _gradedTotalCount++;
      if (isCorrect) {
        _correctCount++;
        _streak++;
        if (_streak > _maxStreak) _maxStreak = _streak;

        int multiplier = 1;
        if (_streak >= 10) {
          multiplier = 10;
        } else if (_streak >= 5) {
          multiplier = 5;
        } else if (_streak >= 3) {
          multiplier = 3;
        }

        _score += 10 * multiplier;

        if (_streak == 3 || _streak == 5 || _streak == 10) {
          _pendingStreakMilestone = _streak;
        }
      } else {
        _streak = 0;
        if (_hearts > 0) {
          _hearts--;
        }

        _wrongAnswers.add({
          'question': currentQ.questionText,
          'userAnswer': userAnswerText,
          'correctAnswer': checkResult.displayAnswer,
          'explanation': checkResult.explanation,
        });
      }
    });

    if (!isCorrect) {
      try {
        await _quizService.deductHeart();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Chưa đồng bộ được tim. Kiểm tra kết nối.')));
        }
      }
    }

    if (!mounted) return;
    if (isCorrect) {
      if (isSoundEnabled) _soundService.playCorrect();
      _showResultSheet(
        true,
        "Chính xác!",
        checkResult.displayAnswer,
        explanation: checkResult.explanation,
      );
    } else {
      if (isSoundEnabled) _soundService.playWrong();
      _showResultSheet(
        false,
        "Sai rồi!",
        "Đáp án đúng: ${checkResult.displayAnswer}",
        explanation: checkResult.explanation,
      );
    }
  }

  void _handleContinue() {
    Navigator.pop(context);

    if (_hearts <= 0) {
      _showOutOfHeartsDialog(advanceOnResume: true);
      return;
    }

    if (_pendingStreakMilestone != null) {
      _showStreakCelebrationDialog(_pendingStreakMilestone!);
    } else {
      _moveToNextQuestion();
    }
  }

  void _moveToNextQuestion() {
    if (_currentQuestionIndex < _steps.length - 1) {
      setState(() {
        _currentQuestionIndex++;
      });
      _setupCurrentQuestion();
    } else {
      _finishQuiz();
    }
  }

  void _showReviewMistakesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 20),
            Text("Ôn lại lỗi sai",
                style: GoogleFonts.dongle(
                    fontSize: 36, fontWeight: FontWeight.bold, height: 1.0)),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: _wrongAnswers.length,
                itemBuilder: (ctx, index) {
                  final item = _wrongAnswers[index];
                  final bool isSpeaking = item['isSpeaking'] == true;
                  final bool isSkippedSpeaking =
                      item['isSkippedSpeaking'] == true;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSkippedSpeaking
                            ? Colors.teal.shade200
                            : Colors.grey.shade200,
                      ),
                      boxShadow: [
                        BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 10,
                            offset: const Offset(0, 4))
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isSpeaking) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: isSkippedSpeaking
                                  ? Colors.teal.shade50
                                  : Colors.indigo.shade50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              isSkippedSpeaking
                                  ? 'Chưa tiện nói • Đã lưu ôn phát âm'
                                  : 'Luyện phát âm • Đã lưu ôn lại',
                              style: GoogleFonts.dongle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: isSkippedSpeaking
                                    ? Colors.teal.shade800
                                    : Colors.indigo.shade700,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ],
                        Text(isSpeaking ? "Câu luyện nói:" : "Câu hỏi:",
                            style: GoogleFonts.dongle(
                                fontSize: 22,
                                color: Colors.grey[600],
                                height: 1.0)),
                        IpaText.rich(
                          item['question']?.toString() ?? '',
                          baseStyle: GoogleFonts.dongle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            height: 1.1,
                            color: Colors.black87,
                          ),
                        ),
                        const Divider(height: 20),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isSkippedSpeaking
                                  ? Icons.volume_off_rounded
                                  : Icons.close,
                              color: isSkippedSpeaking
                                  ? Colors.teal.shade700
                                  : Colors.red,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: RichText(
                                text: TextSpan(children: [
                                  TextSpan(
                                      text: isSkippedSpeaking
                                          ? "Trạng thái: "
                                          : (isSpeaking
                                              ? "Bạn đọc: "
                                              : "Bạn chọn: "),
                                      style: GoogleFonts.dongle(
                                          fontSize: 24,
                                          color: Colors.grey[600])),
                                  TextSpan(
                                      text: "${item['userAnswer']}",
                                      style: GoogleFonts.dongle(
                                          fontSize: 24,
                                          color: isSkippedSpeaking
                                              ? Colors.teal.shade800
                                              : Colors.red,
                                          fontWeight: FontWeight.bold)),
                                ]),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check,
                                color: Colors.green, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: IpaText.rich(
                                "${isSpeaking ? 'Cần đọc: ' : 'Đáp án đúng: '}${item['correctAnswer']}",
                                baseStyle: GoogleFonts.dongle(
                                  fontSize: 24,
                                  color: Colors.green.shade700,
                                  fontWeight: FontWeight.bold,
                                  height: 1.15,
                                ),
                                ipaColor: Colors.blueGrey.shade700,
                              ),
                            ),
                          ],
                        ),
                        if ((item['explanation'] as String?)?.isNotEmpty == true) ...[
                          const SizedBox(height: 6),
                          IpaText.rich(
                            "Giải thích: ${item['explanation']}",
                            baseStyle: GoogleFonts.dongle(
                              fontSize: 22,
                              color: Colors.blueGrey.shade700,
                              height: 1.15,
                            ),
                            ipaColor: Colors.blueGrey.shade800,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- SỬA LỖI ÂM THANH STREAK ---
  Future<void> _showStreakCelebrationDialog(int streak) async {
    // [MỚI] Check cài đặt âm thanh
    final prefs = await SharedPreferences.getInstance();
    bool isSoundEnabled = prefs.getBool('isSoundEnabled') ?? true;

    if (isSoundEnabled) {
      _soundService.playStreak();
    }

    String title = "";
    String message = "";
    Color color = Colors.blue;
    IconData icon = Icons.thumb_up;
    String? emoji;

    if (streak == 3) {
      title = "CHÁY QUÁ!";
      emoji = "🔥";
      message = "Bạn đã đúng 3 câu liên tiếp.\nĐiểm thưởng x3!";
      color = Colors.orange;
      icon = Icons.local_fire_department_rounded;
    } else if (streak == 5) {
      title = "XUẤT SẮC!";
      emoji = "⚡";
      message = "Bạn đã đúng 5 câu liên tiếp.\nĐiểm thưởng x5!";
      color = Colors.deepPurple;
      icon = Icons.flash_on_rounded;
    } else if (streak == 10) {
      title = "THẦN THÁNH!";
      emoji = "👑";
      message = "Bạn đã đúng 10 câu liên tiếp.\nĐiểm thưởng x10!";
      color = Colors.amber.shade800;
      icon = Icons.emoji_events_rounded;
    }

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: color, width: 4),
              boxShadow: [
                BoxShadow(
                    color: color.withOpacity(0.4),
                    blurRadius: 20,
                    offset: const Offset(0, 10))
              ]),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                    color: color.withOpacity(0.1), shape: BoxShape.circle),
                child: Icon(icon, size: 60, color: color),
              ),
              const SizedBox(height: 20),
              Text(title,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                      fontSize: 42,
                      fontWeight: FontWeight.bold,
                      color: color,
                      height: 1.0)),
              if (emoji != null)
                Text(emoji,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 60)),
              const SizedBox(height: 10),
              Text(message,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                      fontSize: 28, color: Colors.grey.shade700, height: 1.2)),
              const SizedBox(height: 30),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: color,
                      shape: const StadiumBorder(),
                      elevation: 5),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _moveToNextQuestion();
                  },
                  child: Text("CHIẾN TIẾP!",
                      style: GoogleFonts.dongle(
                          fontSize: 30,
                          color: Colors.white,
                          fontWeight: FontWeight.bold)),
                ),
              )
            ],
          ),
        ),
        ),
      ),
    );
  }

  void _showOutOfHeartsDialog({
    bool onEntry = false,
    bool advanceOnResume = false,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Icon(Icons.heart_broken, color: Colors.red, size: 60),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Bạn đã hết tim!",
                style: GoogleFonts.dongle(
                  fontSize: 40,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                "Bạn cần ít nhất 1 tim để tiếp tục làm bài.\nHãy vào shop mua thêm tim hoặc thoát bài làm nhé!",
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 25,
                  color: Colors.grey[700],
                  height: 1.15,
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                  ),
                  icon: const Icon(Icons.shopping_bag_rounded,
                      color: Colors.white, size: 22),
                  onPressed: () async {
                    Navigator.of(dialogCtx).pop();
                    await _openHeartShopAndResume(
                      onEntry: onEntry,
                      advanceOnResume: advanceOnResume,
                    );
                  },
                  label: Text(
                    "VÀO SHOP MUA TIM",
                    style: GoogleFonts.dongle(
                      fontSize: 28,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      height: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.grey.shade300, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 8),
                  ),
                  onPressed: () {
                    if (!_forfeitRecorded && _submittedAnswers.isNotEmpty) {
                      _forfeitRecorded = true;
                      unawaited(_quizService.recordForfeitAttempt(
                        attemptId: _attemptId,
                        unitId: widget.unitId,
                        level: widget.level,
                        answers: List<Map<String, dynamic>>.from(
                            _submittedAnswers),
                      ));
                    }
                    Navigator.of(dialogCtx).pop();
                    if (mounted) Navigator.of(context).pop();
                  },
                  child: Text(
                    "THOÁT BÀI LÀM",
                    style: GoogleFonts.dongle(
                      fontSize: 26,
                      color: Colors.grey[700],
                      fontWeight: FontWeight.bold,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openHeartShopAndResume({
    required bool onEntry,
    required bool advanceOnResume,
  }) async {
    int points = 0;
    Timestamp? lastHeartUpdate;
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        points = (doc.data()?['points'] as num?)?.toInt() ?? 0;
        lastHeartUpdate = doc.data()?['lastHeartUpdate'] as Timestamp?;
      } catch (_) {}
    }

    if (!mounted) return;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => HeartShopSheet(
        currentPoints: points,
        currentHearts: _hearts,
        lastHeartUpdate: lastHeartUpdate,
      ),
    );

    if (!mounted) return;
    await _refreshHeartData();
    if (!mounted) return;

    if (_hearts > 0) {
      if (onEntry || _questions.isEmpty) {
        await _loadQuizData();
      } else if (advanceOnResume) {
        _moveToNextQuestion();
      }
    } else {
      _showOutOfHeartsDialog(
        onEntry: onEntry,
        advanceOnResume: advanceOnResume,
      );
    }
  }

  void _showExitConfirmDialog() {
    showDialog(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(32),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 60, color: Colors.orange),
              const SizedBox(height: 16),
              Text("Dừng làm bài?",
                  style: GoogleFonts.dongle(
                      fontSize: 36, fontWeight: FontWeight.bold, height: 1.0)),
              Text("Tiến độ bài kiểm tra này sẽ bị mất.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                      fontSize: 26, color: Colors.grey, height: 1.1)),
              const SizedBox(height: 30),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(dialogCtx).pop();
                        if (mounted) Navigator.of(context).pop();
                      },
                      child: Text("THOÁT",
                          style: GoogleFonts.dongle(
                              fontSize: 28,
                              color: Colors.red,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: Text("Ở LẠI",
                          style: GoogleFonts.dongle(
                              fontSize: 28,
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              )
            ],
          ),
        ),
        ),
      ),
    );
  }

  // --- SỬA LỖI ÂM THANH KẾT THÚC ---
  Future<void> _finishQuiz() async {
    if (_savingResult) return;
    setState(() => _savingResult = true);
    final int localTotal =
        _gradedTotalCount > 0 ? _gradedTotalCount : _questions.length;
    try {
      final serverResult = await _quizService.finishQuiz(
        _score,
        widget.unitId,
        level: widget.level,
        correctCount: _correctCount,
        totalQuestions: localTotal,
        attemptId: _attemptId,
        submittedAnswers: _submittedAnswers,
      );
      if (mounted) {
        setState(() {
          _score = serverResult.pointsEarned;
          _correctCount = serverResult.correctCount;
          _gradedTotalCount = serverResult.totalQuestions;
          _quizPassed = serverResult.passed;
          if (serverResult.maxStreak > _maxStreak) {
            _maxStreak = serverResult.maxStreak;
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _savingResult = false);
      final retry = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
                title: const Text('Chưa lưu được kết quả'),
                content: const Text(
                    'Kiểm tra kết nối rồi nhấn thử lại. Kết quả chỉ được cộng điểm một lần.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Thử lại'))
                ],
              ));
      if (retry == true && mounted) await _finishQuiz();
      return;
    } finally {
      if (mounted) {
        setState(() => _savingResult = false);
      } else {
        _savingResult = false;
      }
    }

    // [MỚI] Check cài đặt âm thanh
    final prefs = await SharedPreferences.getInstance();
    bool isSoundEnabled = prefs.getBool('isSoundEnabled') ?? true;
    if (isSoundEnabled) {
      _soundService.playFinish();
    }

    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: AppColors.primary, width: 4),
              boxShadow: [
                BoxShadow(
                    color: Colors.black26,
                    blurRadius: 20,
                    offset: const Offset(0, 10))
              ]),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              const Icon(Icons.emoji_events_rounded,
                  size: 80, color: Colors.amber),
              const SizedBox(height: 10),
              Text(
                  _quizPassed
                      ? "ĐẠT • ${widget.level}"
                      : "CẦN ÔN THÊM • ${widget.level}",
                  style: GoogleFonts.dongle(
                      fontSize: 40,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                      height: 1.0)),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Expanded(
                    child: _buildResultStat(
                        "Đúng",
                        "$_correctCount/${_gradedTotalCount > 0 ? _gradedTotalCount : _questions.length}",
                        Colors.blue),
                  ),
                  Expanded(
                    child: _buildResultStat("Điểm", "+$_score", Colors.green),
                  ),
                  Expanded(
                    child:
                        _buildResultStat("Streak", "$_maxStreak", Colors.orange),
                  ),
                ],
              ),
              if (_speakingTotalCount > 0) ...[
                const SizedBox(height: 12),
                Builder(builder: (_) {
                  final savedSpeaking =
                      _speakingFailedCount + _speakingSkippedCount;
                  final String summaryText = savedSpeaking == 0
                      ? 'Luyện nói đạt: $_speakingPassedCount/$_speakingTotalCount câu'
                      : (_speakingPassedCount > 0
                          ? 'Luyện nói đạt $_speakingPassedCount/$_speakingTotalCount • $savedSpeaking câu cần ôn'
                          : 'Đã lưu $savedSpeaking câu phát âm để ôn lại');
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: _speakingPassedCount > 0
                          ? Colors.teal.shade50
                          : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _speakingPassedCount > 0
                            ? Colors.teal.shade200
                            : Colors.orange.shade200,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _speakingPassedCount > 0
                              ? Icons.mic_rounded
                              : Icons.record_voice_over_rounded,
                          size: 18,
                          color: _speakingPassedCount > 0
                              ? Colors.teal.shade700
                              : Colors.orange.shade800,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            summaryText,
                            style: GoogleFonts.dongle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: _speakingPassedCount > 0
                                  ? Colors.teal.shade800
                                  : Colors.orange.shade900,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
              const SizedBox(height: 24),
              if (_wrongAnswers.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SizedBox(
                    width: double.infinity,
                    height: 45,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.red, width: 2),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => _showReviewMistakesSheet(),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _wrongAnswers.every(
                                  (m) => m['isSkippedSpeaking'] == true)
                              ? "XEM CÂU CẦN ÔN (${_wrongAnswers.length})"
                              : "XEM LẠI LỖI SAI (${_wrongAnswers.length})",
                          maxLines: 1,
                          style: GoogleFonts.dongle(
                              fontSize: 24,
                              color: Colors.red,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                ),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: const StadiumBorder(),
                      elevation: 5),
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pop(context);
                  },
                  child: Text("TUYỆT VỜI",
                      style: GoogleFonts.dongle(
                          fontSize: 28,
                          color: Colors.white,
                          fontWeight: FontWeight.bold)),
                ),
              )
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildResultStat(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value,
              maxLines: 1,
              style: GoogleFonts.dongle(
                  fontSize: 44,
                  fontWeight: FontWeight.bold,
                  color: color,
                  height: 1.0)),
        ),
        Text(label,
            style: GoogleFonts.dongle(
                fontSize: 23, color: Colors.grey, height: 1.0)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _outOfHeartsOnEntry) {
      return const PopScope(
        canPop: false,
        child: Scaffold(
          backgroundColor: Colors.white,
          body: Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          ),
        ),
      );
    }
    if (_loadError != null || _steps.isEmpty) {
      return Scaffold(
        appBar: AppBar(leading: const BackButton()),
        body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_loadError ?? 'Chủ đề này chưa có câu hỏi.'),
          TextButton(onPressed: _loadQuizData, child: const Text('Thử lại')),
        ])),
      );
    }

    final currentStep = _steps[_currentQuestionIndex];
    final currentQ = currentStep.question;
    final currentSpeaking = currentStep.speaking;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _showExitConfirmDialog();
      },
      child: Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.grey),
          onPressed: () => _showExitConfirmDialog(),
        ),
        title: Row(
          children: [
            Expanded(
              child: LinearPercentIndicator(
                padding: EdgeInsets.zero,
                lineHeight: 12.0,
                percent: (_currentQuestionIndex + 1) / _steps.length,
                progressColor:
                    currentStep.isSpeaking ? Colors.teal : AppColors.primary,
                backgroundColor: Colors.grey.shade200,
                barRadius: const Radius.circular(10),
                animation: true,
                animateFromLastPercent: true,
              ),
            ),
            const SizedBox(width: 10),
            const Icon(Icons.favorite, color: Colors.red, size: 28),
            const SizedBox(width: 4),
            Text("$_hearts",
                style: GoogleFonts.dongle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                    height: 1.0)),
          ],
        ),
      ),
      body: Stack(
        children: [
          Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      currentStep.isSpeaking
                          ? "Luyện nói • Bước ${_currentQuestionIndex + 1}/${_steps.length}"
                          : "Câu ${_currentQuestionIndex + 1}/${_steps.length}",
                      style:
                          GoogleFonts.dongle(fontSize: 24, color: Colors.grey)),
                  if (currentSpeaking != null) ...[
                    const SizedBox(height: 6),
                    SpeakingPracticeCard(
                      key: ValueKey(currentSpeaking.id),
                      challenge: currentSpeaking,
                      recognizer: widget.speechRecognizer,
                      onSpeakSample: _speakWithRate,
                      onEvaluated: _onSpeakingEvaluated,
                      onSkip: _skipSpeakingStep,
                      showSkipButton: true,
                      skipButtonLabel: _speakingAttemptsUsed > 0
                          ? 'Chưa đọc được (Tính sai & tiếp tục)'
                          : 'Hiện chưa tiện nói (Bỏ qua)',
                      showNoHeartLossBadge: false,
                      maxAttempts: _maxSpeakingAttempts,
                      attemptsUsed: _speakingAttemptsUsed,
                      isLocked: _speakingStepResolved,
                    ),
                  ] else if (currentQ != null) ...[
                    if (currentQ.type == QuestionType.listening)
                      GestureDetector(
                        onTap: () => _speak(currentQ.questionText),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(16)),
                          child: const Icon(Icons.volume_up_rounded,
                              color: Colors.white, size: 50),
                        ),
                      )
                    else
                      IpaText.rich(
                        currentQ.questionText,
                        baseStyle: GoogleFonts.dongle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          height: 1.1,
                          color: Colors.black87,
                        ),
                      ),
                    const SizedBox(height: 30),
                    if (currentQ.type == QuestionType.multipleChoice ||
                        currentQ.type == QuestionType.listening)
                      _buildMultipleChoiceArea(currentQ)
                    else if (currentQ.type == QuestionType.arrange)
                      _buildArrangeArea()
                    else if (currentQ.type == QuestionType.typing)
                      _buildTypingArea(),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: SizedBox(
              height: 56,
              width: double.infinity,
              child: currentStep.isSpeaking
                  ? ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _speakingPassedForStep
                            ? Colors.green
                            : AppColors.primary,
                        disabledBackgroundColor: Colors.grey.shade200,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        elevation: _speakingStepResolved ? 4 : 0,
                      ),
                      onPressed:
                          _speakingStepResolved ? _moveToNextQuestion : null,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _speakingStepResolved
                              ? "TIẾP TỤC"
                              : (_speakingAttemptsUsed == 0
                                  ? "BẤM MICRO ĐỂ ĐỌC"
                                  : "THỬ ĐỌC LẠI (CÒN ${_maxSpeakingAttempts - _speakingAttemptsUsed} LẦN)"),
                          maxLines: 1,
                          style: GoogleFonts.dongle(
                            fontSize: _speakingStepResolved ? 30 : 25,
                            color: _speakingStepResolved
                                ? Colors.white
                                : Colors.grey.shade500,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    )
                  : ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        disabledBackgroundColor: Colors.grey.shade300,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        elevation: _canSubmit() ? 4 : 0,
                      ),
                      onPressed:
                          (_canSubmit() && !_checkingAnswer) ? _checkAnswer : null,
                      child: _checkingAnswer
                          ? const SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2.5),
                            )
                          : Text("KIỂM TRA",
                              style: GoogleFonts.dongle(
                                  fontSize: 30,
                                  color:
                                      _canSubmit() ? Colors.white : Colors.grey,
                                  fontWeight: FontWeight.bold)),
                    ),
            ),
          )
        ],
      ),
          if (_savingResult)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.35),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(
                            color: AppColors.primary),
                        const SizedBox(height: 12),
                        Text(
                          'Đang lưu kết quả...',
                          style: GoogleFonts.dongle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
    );
  }

  bool _canSubmit() {
    if (_isChecked || _steps.isEmpty) return false;
    final q = _steps[_currentQuestionIndex].question;
    if (q == null) return false;
    if (q.type == QuestionType.arrange) return _arrangeSelectedWords.isNotEmpty;
    if (q.type == QuestionType.typing) return _typeController.text.isNotEmpty;
    return _selectedAnswer != null;
  }

  Widget _buildMultipleChoiceArea(QuestionModel q) {
    return Column(
      children: q.options!.map((option) {
        bool isSelected = _selectedAnswer == option;
        return GestureDetector(
          onTap: _isChecked
              ? null
              : () => setState(() => _selectedAnswer = option),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primary.withOpacity(0.1)
                  : Colors.white,
              border: Border.all(
                  color: isSelected ? AppColors.primary : Colors.grey.shade300,
                  width: isSelected ? 2 : 1),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                    child: Text(option,
                        style: GoogleFonts.dongle(
                            fontSize: 26,
                            color: isSelected
                                ? AppColors.primary
                                : Colors.black87))),
                if (isSelected)
                  const Icon(Icons.check_circle, color: AppColors.primary)
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTypingArea() {
    return TextField(
      controller: _typeController,
      enabled: !_isChecked,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: "Nhập đáp án tại đây...",
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      style: GoogleFonts.dongle(fontSize: 28),
    );
  }

  Widget _buildArrangeArea() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 80),
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: Colors.grey.shade300, width: 2))),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _arrangeSelectedWords.map((word) {
              return ActionChip(
                label: Text(word, style: GoogleFonts.dongle(fontSize: 24)),
                backgroundColor: Colors.white,
                side: BorderSide(color: Colors.grey.shade300),
                onPressed: _isChecked
                    ? null
                    : () {
                        setState(() {
                          _arrangeSelectedWords.remove(word);
                          _arrangeAvailableWords.add(word);
                        });
                      },
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 40),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: _arrangeAvailableWords.map((word) {
            return ActionChip(
              label: Text(word, style: GoogleFonts.dongle(fontSize: 24)),
              backgroundColor: Colors.white,
              elevation: 2,
              side: BorderSide(color: Colors.grey.shade300),
              onPressed: _isChecked
                  ? null
                  : () {
                      setState(() {
                        _arrangeAvailableWords.remove(word);
                        _arrangeSelectedWords.add(word);
                      });
                    },
            );
          }).toList(),
        ),
      ],
    );
  }

  void _showResultSheet(bool isCorrect, String title, String message,
      {String? explanation}) {
    Color color = isCorrect ? Colors.green : Colors.red;
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => PopScope(
        canPop: false,
        child: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
                color: isCorrect ? Colors.green.shade50 : Colors.red.shade50,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24))),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(isCorrect ? Icons.check_circle : Icons.cancel,
                          color: color, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(title,
                            style: GoogleFonts.dongle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: color,
                                height: 1.0)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(message,
                      style: GoogleFonts.dongle(
                          fontSize: 24, color: color, height: 1.1)),
                  if (explanation != null && explanation.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    IpaText.rich(
                      explanation,
                      baseStyle: GoogleFonts.dongle(
                        fontSize: 22,
                        color: Colors.black87,
                        height: 1.2,
                      ),
                      ipaColor: Colors.blueGrey.shade800,
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: color, shape: const StadiumBorder()),
                      onPressed: _handleContinue,
                      child: Text("TIẾP TỤC",
                          style: GoogleFonts.dongle(
                              fontSize: 28,
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    ),
                  )
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
