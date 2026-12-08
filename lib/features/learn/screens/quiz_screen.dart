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
import '../services/question_service.dart';
import '../services/quiz_service.dart';
import '../../home/widgets/heart_shop_sheet.dart';
import '../../../core/services/sound_service.dart';
import '../../../widgets/ipa_text.dart';

class QuizScreen extends StatefulWidget {
  final int unitId;
  final String level;
  const QuizScreen({super.key, required this.unitId, required this.level});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final QuizService _quizService = QuizService();
  final QuestionService _questionService = QuestionService();
  final FlutterTts _flutterTts = FlutterTts();
  final SoundService _soundService = SoundService();

  List<QuestionModel> _questions = [];
  bool _isLoading = true;
  bool _outOfHeartsOnEntry = false;
  String? _loadError;

  int _currentQuestionIndex = 0;
  int _hearts = 0;
  int _score = 0;
  int _correctCount = 0;
  bool _savingResult = false;
  bool _checkingAnswer = false;
  bool _forfeitRecorded = false;
  late final String _attemptId =
      FirebaseFirestore.instance.collection('quizAttemptIds').doc().id;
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
    await _flutterTts.setLanguage("en-US");
    await _flutterTts.setSpeechRate(0.5);
  }

  void _speak(String text) => _flutterTts.speak(text);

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
      final questions = await _questionService.getQuestionsByUnit(widget.unitId,
          level: widget.level);
      if (!mounted) return;
      questions.shuffle();
      setState(() {
        _questions = questions.take(10).toList();
        _currentQuestionIndex = 0;
        _submittedAnswers.clear();
        _wrongAnswers = [];
        _score = 0;
        _correctCount = 0;
        _streak = 0;
        _maxStreak = 0;
        _isLoading = false;
      });
      if (_questions.isNotEmpty) _setupCurrentQuestion();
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
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists && mounted) {
        setState(() {
          _hearts = doc.data()?['hearts'] ?? 0;
        });
      }
    }
  }

  void _setupCurrentQuestion() {
    if (_questions.isEmpty) return;

    final q = _questions[_currentQuestionIndex];
    _isChecked = false;
    _selectedAnswer = null;
    _pendingStreakMilestone = null;
    _typeController.clear();

    if (q.type == QuestionType.arrange) {
      _arrangeSelectedWords = [];
      _arrangeAvailableWords = List<String>.from(q.options ?? []);
      _arrangeAvailableWords.shuffle();
    } else if (q.type == QuestionType.listening) {
      _speak(q.questionText);
    }
  }

  // --- CHẤM ĐÁP ÁN QUA SERVER (POST /api/quiz/check) ---
  Future<void> _checkAnswer() async {
    if (_checkingAnswer || _isChecked) return;
    if (_selectedAnswer == null &&
        _typeController.text.trim().isEmpty &&
        _arrangeSelectedWords.isEmpty) return;

    if (_hearts <= 0) {
      _showOutOfHeartsDialog();
      return;
    }

    setState(() => _checkingAnswer = true);
    final currentQ = _questions[_currentQuestionIndex];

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
    if (_currentQuestionIndex < _questions.length - 1) {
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
                  return Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.grey.shade200),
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
                        Text("Câu hỏi:",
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
                            const Icon(Icons.close,
                                color: Colors.red, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: RichText(
                                text: TextSpan(children: [
                                  TextSpan(
                                      text: "Bạn chọn: ",
                                      style: GoogleFonts.dongle(
                                          fontSize: 24,
                                          color: Colors.grey[600])),
                                  TextSpan(
                                      text: "${item['userAnswer']}",
                                      style: GoogleFonts.dongle(
                                          fontSize: 24,
                                          color: Colors.red,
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
                              child: RichText(
                                text: TextSpan(children: [
                                  TextSpan(
                                      text: "Đáp án đúng: ",
                                      style: GoogleFonts.dongle(
                                          fontSize: 24,
                                          color: Colors.grey[600])),
                                  TextSpan(
                                      text: "${item['correctAnswer']}",
                                      style: GoogleFonts.dongle(
                                          fontSize: 24,
                                          color: Colors.green,
                                          fontWeight: FontWeight.bold)),
                                ]),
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
    );
  }

  // --- SỬA LỖI ÂM THANH KẾT THÚC ---
  Future<void> _finishQuiz() async {
    if (_savingResult) return;
    _savingResult = true;
    try {
      final serverResult = await _quizService.finishQuiz(
        _score,
        widget.unitId,
        level: widget.level,
        correctCount: _correctCount,
        totalQuestions: _questions.length,
        attemptId: _attemptId,
        submittedAnswers: _submittedAnswers,
      );
      if (mounted) {
        setState(() {
          _score = serverResult.pointsEarned;
          _correctCount = serverResult.correctCount;
          if (serverResult.maxStreak > _maxStreak) {
            _maxStreak = serverResult.maxStreak;
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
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
      _savingResult = false;
      if (retry == true && mounted) await _finishQuiz();
      return;
    } finally {
      _savingResult = false;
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.emoji_events_rounded,
                  size: 80, color: Colors.amber),
              const SizedBox(height: 10),
              Text(
                  _correctCount / _questions.length >= 0.7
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
                  _buildResultStat("Đúng",
                      "$_correctCount/${_questions.length}", Colors.blue),
                  _buildResultStat("Điểm", "+$_score", Colors.green),
                  _buildResultStat("Streak", "$_maxStreak", Colors.orange),
                ],
              ),
              const SizedBox(height: 30),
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
                      child: Text("XEM LẠI LỖI SAI (${_wrongAnswers.length})",
                          style: GoogleFonts.dongle(
                              fontSize: 24,
                              color: Colors.red,
                              fontWeight: FontWeight.bold)),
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
    );
  }

  Widget _buildResultStat(String label, String value, Color color) {
    return Column(
      children: [
        Text(value,
            style: GoogleFonts.dongle(
                fontSize: 48,
                fontWeight: FontWeight.bold,
                color: color,
                height: 1.0)),
        Text(label,
            style: GoogleFonts.dongle(
                fontSize: 24, color: Colors.grey, height: 1.0)),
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
    if (_loadError != null || _questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(leading: const BackButton()),
        body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_loadError ?? 'Chủ đề này chưa có câu hỏi.'),
          TextButton(onPressed: _loadQuizData, child: const Text('Thử lại')),
        ])),
      );
    }

    final currentQ = _questions[_currentQuestionIndex];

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
                lineHeight: 12.0,
                percent: (_currentQuestionIndex + 1) / _questions.length,
                progressColor: AppColors.primary,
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
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text("Câu ${_currentQuestionIndex + 1}",
                      style:
                          GoogleFonts.dongle(fontSize: 24, color: Colors.grey)),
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
                    _buildTypingArea()
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: SizedBox(
              height: 56,
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  disabledBackgroundColor: Colors.grey.shade300,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  elevation: _canSubmit() ? 4 : 0,
                ),
                onPressed: (_canSubmit() && !_checkingAnswer) ? _checkAnswer : null,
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
                            color: _canSubmit() ? Colors.white : Colors.grey,
                            fontWeight: FontWeight.bold)),
              ),
            ),
          )
        ],
      ),
    ),
    );
  }

  bool _canSubmit() {
    if (_isChecked) return false;
    final q = _questions[_currentQuestionIndex];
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
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => PopScope(
        canPop: false,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
              color: isCorrect ? Colors.green.shade50 : Colors.red.shade50,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24))),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(isCorrect ? Icons.check_circle : Icons.cancel,
                      color: color, size: 32),
                  const SizedBox(width: 10),
                  Text(title,
                      style: GoogleFonts.dongle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: color,
                          height: 1.0)),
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
    );
  }
}
