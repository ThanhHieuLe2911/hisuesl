import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/core/services/sound_service.dart';
import 'package:hisuesl/features/learn/models/question_model.dart';
import 'package:hisuesl/features/speaking/models/speaking_models.dart';
import 'package:hisuesl/features/speaking/services/speech_service.dart';
import 'package:hisuesl/features/speaking/widgets/speaking_practice_card.dart';
import 'package:hisuesl/widgets/ipa_text.dart';
import '../models/srs_item.dart';
import '../services/srs_service.dart';

/// Màn hình Ôn tập thông minh SRS (Spaced Repetition System):
/// - Tự động tải các câu hay sai đến hạn ôn (hoặc ôn sớm / ôn hồi +1 tim).
/// - Không trừ tim khi làm sai; cập nhật chu kỳ SM-2/Leitner trực tiếp trên server.
class SrsReviewScreen extends StatefulWidget {
  final bool includeUpcoming;
  final bool forHeartRecovery;
  final bool excludeSpeaking;
  final int? sessionLimit;
  final SrsService? srsService;
  final SpeechRecognizerAdapter? speechRecognizer;

  const SrsReviewScreen({
    super.key,
    this.includeUpcoming = false,
    this.forHeartRecovery = false,
    this.excludeSpeaking = false,
    this.sessionLimit,
    this.srsService,
    this.speechRecognizer,
  });

  @override
  State<SrsReviewScreen> createState() => _SrsReviewScreenState();
}

class _SrsReviewScreenState extends State<SrsReviewScreen> {
  late final SrsService _srsService = widget.srsService ?? SrsService();
  final FlutterTts _flutterTts = FlutterTts();
  final SoundService _soundService = SoundService();
  final TextEditingController _typeController = TextEditingController();

  late bool _includeUpcoming = widget.includeUpcoming;
  bool _isLoading = true;
  String? _loadError;
  SrsSummary _summary = SrsSummary.empty;
  List<SrsItem> _items = [];

  int _currentIndex = 0;
  int _correctCount = 0;
  int _dueCorrectCount = 0;
  int _reviewedCount = 0;
  int _skippedCount = 0;
  bool _sessionHasDueItems = false;
  bool _inRemediationRound = false;
  int _remediatedFixedCount = 0;
  final List<SrsItem> _retryQueue = [];
  final Map<String, int> _remediationAttempts = {};
  static const int _maxRemediationAttempts = 2;

  bool _isChecked = false;
  bool _submitting = false;
  bool _finishing = false;

  dynamic _selectedAnswer;
  List<String> _arrangeAvailableWords = [];
  List<String> _arrangeSelectedWords = [];
  String? _lastSpeakingSpoken;
  bool _speakingEvaluated = false;
  bool _speakingPassedLocally = false;

  @override
  void initState() {
    super.initState();
    _initTts();
    _loadQueue();
  }

  @override
  void dispose() {
    _flutterTts.stop();
    _typeController.dispose();
    super.dispose();
  }

  Future<void> _initTts() async {
    try {
      await _flutterTts.setLanguage('en-US');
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
      await _flutterTts.setLanguage('en-US');
      await _flutterTts.setSpeechRate(slow ? 0.34 : 0.48);
      await _flutterTts.speak(text);
    } catch (_) {}
  }

  Future<void> _loadQueue() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await _srsService.fetchQueue(
        limit: widget.sessionLimit ?? (widget.forHeartRecovery ? 5 : 10),
        includeUpcoming: _includeUpcoming,
        excludeSpeaking: widget.excludeSpeaking,
      );
      if (!mounted) return;
      final orderedItems = _interleaveSpeaking(res.items);
      setState(() {
        _summary = res.summary;
        _items = orderedItems;
        _currentIndex = 0;
        _correctCount = 0;
        _dueCorrectCount = 0;
        _reviewedCount = 0;
        _skippedCount = 0;
        _sessionHasDueItems = res.items.any((it) => it.isDue);
        _inRemediationRound = false;
        _remediatedFixedCount = 0;
        _retryQueue.clear();
        _remediationAttempts.clear();
        _isLoading = false;
      });
      if (_items.isNotEmpty) {
        _setupCurrentItem();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  /// Interleaves speaking challenges evenly among standard review questions
  /// while preserving urgency ordering within each group so learners don't get
  /// a monotonous block of 5 speaking cards in a row.
  List<SrsItem> _interleaveSpeaking(List<SrsItem> items) {
    final standard = items.where((e) => !e.isSpeaking).toList();
    final speaking = items.where((e) => e.isSpeaking).toList();
    if (standard.isEmpty || speaking.isEmpty) return List<SrsItem>.from(items);

    final result = <SrsItem>[];
    final step = (standard.length / speaking.length).ceil().clamp(1, 3);
    int stdIdx = 0;
    int spkIdx = 0;
    while (stdIdx < standard.length || spkIdx < speaking.length) {
      for (int i = 0; i < step && stdIdx < standard.length; i++) {
        result.add(standard[stdIdx++]);
      }
      if (spkIdx < speaking.length) {
        result.add(speaking[spkIdx++]);
      }
    }
    return result;
  }

  void _setupCurrentItem() {
    if (_items.isEmpty) return;
    final item = _items[_currentIndex];
    final q = item.question;
    _isChecked = false;
    _selectedAnswer = null;
    _lastSpeakingSpoken = null;
    _speakingEvaluated = false;
    _speakingPassedLocally = false;
    _typeController.clear();

    if (item.isSpeaking) return;

    if (q.type == QuestionType.arrange) {
      _arrangeSelectedWords = [];
      _arrangeAvailableWords = List<String>.from(q.options ?? const []);
      _arrangeAvailableWords.shuffle();
    } else if (q.type == QuestionType.listening) {
      _speak(q.questionText);
    }
  }

  Future<void> _onSrsSpeakingEvaluated(PronunciationEvaluation eval) async {
    if (_isChecked || _submitting) return;
    setState(() {
      _lastSpeakingSpoken = eval.spokenText;
      _speakingEvaluated = true;
      _speakingPassedLocally = eval.passed;
    });
    if (eval.passed) {
      await _submitReviewAnswer(eval.spokenText);
    }
  }

  void _skipSrsSpeakingItem() {
    if (_isChecked || _submitting) return;
    if (!_inRemediationRound) {
      _skippedCount++;
    }
    _moveToNext();
  }

  bool _canSubmit() {
    if (_isChecked || _submitting || _items.isEmpty) return false;
    final item = _items[_currentIndex];
    if (item.isSpeaking) {
      return _speakingEvaluated && !_speakingPassedLocally;
    }
    final q = item.question;
    if (q.type == QuestionType.arrange) return _arrangeSelectedWords.isNotEmpty;
    if (q.type == QuestionType.typing) {
      return _typeController.text.trim().isNotEmpty;
    }
    return _selectedAnswer != null;
  }

  Future<void> _checkCurrentAnswer() async {
    if (!_canSubmit()) return;
    final item = _items[_currentIndex];
    if (item.isSpeaking) {
      await _submitReviewAnswer(_lastSpeakingSpoken ?? '');
      return;
    }

    final q = item.question;
    dynamic rawAnswer;
    if (q.type == QuestionType.arrange) {
      rawAnswer = List<String>.from(_arrangeSelectedWords);
    } else if (q.type == QuestionType.typing) {
      rawAnswer = _typeController.text.trim();
    } else {
      rawAnswer = _selectedAnswer?.toString() ?? '';
    }
    await _submitReviewAnswer(rawAnswer);
  }

  Future<void> _submitReviewAnswer(dynamic rawAnswer) async {
    if (_isChecked || _submitting || _items.isEmpty) return;
    setState(() => _submitting = true);

    final item = _items[_currentIndex];
    SrsReviewResult result;
    try {
      result = await _srsService.submitReview(
        item.questionId,
        rawAnswer,
        isRetry: _inRemediationRound,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
      return;
    }

    bool isSoundEnabled = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      isSoundEnabled = prefs.getBool('isSoundEnabled') ?? true;
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _isChecked = true;
      _submitting = false;
      if (!_inRemediationRound) {
        _reviewedCount++;
        if (result.isCorrect) {
          _correctCount++;
          if (item.isDue && result.scheduleUpdated) {
            _dueCorrectCount++;
          }
        } else {
          // Immediate Remediation (Duolingo-style): queue missed item for end-of-session retry
          _retryQueue.add(item);
        }
      } else {
        if (result.isCorrect) {
          _remediatedFixedCount++;
        } else {
          final used = (_remediationAttempts[item.questionId] ?? 0) + 1;
          _remediationAttempts[item.questionId] = used;
          if (used < _maxRemediationAttempts) {
            _retryQueue.add(item);
          }
        }
      }
    });

    if (isSoundEnabled) {
      if (result.isCorrect) {
        _soundService.playCorrect();
      } else {
        _soundService.playWrong();
      }
    }

    _showReviewResultSheet(result);
  }

  void _showReviewResultSheet(SrsReviewResult result) {
    final bool isCorrect = result.isCorrect;
    final Color color = isCorrect ? Colors.green : Colors.orange.shade800;
    final Color bg = isCorrect ? Colors.green.shade50 : Colors.orange.shade50;
    final String scheduleMsg;
    if (_inRemediationRound) {
      scheduleMsg = isCorrect
          ? 'Đã sửa đúng! Hệ thống sẽ nhắc lại sau 1 ngày để nhớ chắc.'
          : 'Hãy ghi nhớ đáp án đúng — hệ thống sẽ nhắc lại vào ngày mai.';
    } else if (isCorrect && result.masteryStage == 'mastered' && result.scheduleUpdated) {
      scheduleMsg =
          'Xuất sắc! Bạn đã vượt qua đủ 4 chu kỳ và nhớ vững câu này!';
    } else if (isCorrect && result.isEarlyAdvance && result.scheduleUpdated) {
      scheduleMsg =
          'Tiến bộ tốt! Đã nâng lịch ôn lên sau ${result.intervalDays} ngày';
    } else if (isCorrect && !result.scheduleUpdated) {
      scheduleMsg =
          'Câu này đã nâng bậc hôm nay — giữ lịch sau ${result.intervalDays} ngày để nhớ bền hơn';
    } else if (isCorrect) {
      scheduleMsg =
          'Ghi nhớ tốt! Sẽ nhắc ôn lại sau ${result.intervalDays} ngày';
    } else {
      scheduleMsg =
          'Sẽ sửa lại ngay cuối buổi và nhắc ôn tiếp sau ${result.intervalDays} ngày';
    }

    final String nextButtonLabel = _currentIndex < _items.length - 1
        ? 'TIẾP TỤC'
        : (_retryQueue.isNotEmpty
            ? 'SỬA ${_retryQueue.length} CÂU VỪA NHẦM'
            : 'HOÀN TẤT ÔN TẬP');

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
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
            decoration: BoxDecoration(
              color: bg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isCorrect
                            ? Icons.check_circle_rounded
                            : Icons.refresh_rounded,
                        color: color,
                        size: 30,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isCorrect ? 'Chính xác!' : 'Cần ôn thêm!',
                          style: GoogleFonts.dongle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: color,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isCorrect
                        ? result.displayAnswer
                        : 'Đáp án đúng: ${result.displayAnswer}',
                    style: GoogleFonts.dongle(
                      fontSize: 24,
                      color: color,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                    ),
                  ),
                  if (result.explanation.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    IpaText.rich(
                      result.explanation,
                      baseStyle: GoogleFonts.dongle(
                        fontSize: 22,
                        color: Colors.black87,
                        height: 1.2,
                      ),
                      ipaColor: Colors.blueGrey.shade800,
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: color.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.psychology_rounded, color: color, size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            scheduleMsg,
                            style: GoogleFonts.dongle(
                              fontSize: 21,
                              color: Colors.black87,
                              fontWeight: FontWeight.bold,
                              height: 1.05,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: color,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _moveToNext();
                      },
                      child: Text(
                        nextButtonLabel,
                        style: GoogleFonts.dongle(
                          fontSize: 28,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _moveToNext() {
    if (_currentIndex < _items.length - 1) {
      setState(() => _currentIndex++);
      _setupCurrentItem();
    } else if (_retryQueue.isNotEmpty) {
      setState(() {
        _items = List<SrsItem>.from(_retryQueue);
        _retryQueue.clear();
        _currentIndex = 0;
        _inRemediationRound = true;
      });
      _setupCurrentItem();
    } else {
      _finishSession();
    }
  }

  Future<void> _finishSession() async {
    if (_finishing) return;
    _finishing = true;

    final int totalSubmitted = _reviewedCount;
    final bool isEarlyPractice = !_sessionHasDueItems;
    SrsSessionReward reward;
    try {
      reward = await _srsService.completeSessionReward(
        correctCount: _correctCount,
        totalCount: totalSubmitted,
        dueCorrectCount: _dueCorrectCount,
        recoverHeart: widget.forHeartRecovery,
        isEarlyPractice: isEarlyPractice,
      );
      // Refresh SRS queue summary & reschedule local reminder notification
      try {
        final refreshed = await _srsService.fetchQueue(limit: 1);
        await _srsService.syncSrsReminderNotification(refreshed.summary);
      } catch (_) {}
    } catch (_) {
      reward = SrsSessionReward(
        pointsEarned: 0,
        heartRecovered: false,
        newHearts: 0,
        passed: totalSubmitted > 0 && (_correctCount / totalSubmitted) >= 0.7,
      );
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('isSoundEnabled') ?? true) {
        _soundService.playFinish();
      }
    } catch (_) {}

    if (!mounted) return;

    final String dialogTitle;
    final IconData dialogIcon;
    final Color dialogAccent;
    if (totalSubmitted == 0) {
      dialogTitle = 'Chưa có câu nào được trả lời';
      dialogIcon = Icons.info_outline_rounded;
      dialogAccent = Colors.blueGrey;
    } else if (reward.passed) {
      dialogTitle = 'Làm tốt lắm!';
      dialogIcon = reward.heartRecovered
          ? Icons.favorite_rounded
          : Icons.emoji_events_rounded;
      dialogAccent = reward.heartRecovered ? Colors.redAccent : Colors.green;
    } else if (_correctCount > 0) {
      dialogTitle = 'Cần cố gắng thêm!';
      dialogIcon = Icons.trending_up_rounded;
      dialogAccent = Colors.orange.shade700;
    } else {
      dialogTitle = 'Chưa đạt lượt ôn này';
      dialogIcon = Icons.refresh_rounded;
      dialogAccent = Colors.orange.shade800;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: dialogAccent,
                width: 3,
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    dialogIcon,
                    size: 72,
                    color: dialogAccent,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    dialogTitle,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dongle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: dialogAccent,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _summaryStat(
                            'Chính xác',
                            '$_correctCount/$totalSubmitted',
                            Colors.blue),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: isEarlyPractice
                            ? _summaryStat('Chế độ', 'Luyện thêm', Colors.teal)
                            : _summaryStat('Điểm ôn', '+${reward.pointsEarned}',
                                Colors.green),
                      ),
                    ],
                  ),
                if (_skippedCount > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Đã bỏ qua $_skippedCount câu phát âm',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dongle(
                      fontSize: 21,
                      color: Colors.grey.shade600,
                      height: 1.05,
                    ),
                  ),
                ],
                if (reward.streakIncremented && reward.newDayStreak > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.local_fire_department_rounded,
                              color: AppColors.streak, size: 20),
                          const SizedBox(width: 4),
                          Text(
                            'Chuỗi ${reward.newDayStreak} ngày!',
                            maxLines: 1,
                            style: GoogleFonts.dongle(
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade900,
                              height: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_remediatedFixedCount > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Text(
                      'Đã sửa đúng $_remediatedFixedCount câu vừa nhầm!',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dongle(
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                        height: 1.0,
                      ),
                    ),
                  ),
                ],
                if (isEarlyPractice && !reward.heartRecovered) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Mỗi câu được nâng tối đa 1 bậc chu kỳ mỗi ngày để đảm bảo nhớ lâu.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dongle(
                      fontSize: 21,
                      color: Colors.grey.shade600,
                      height: 1.1,
                    ),
                  ),
                ],
                if (reward.heartRecovered) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.favorite_rounded,
                              color: Colors.red, size: 22),
                          const SizedBox(width: 6),
                          Text(
                            '+1 Tim miễn phí! (${reward.newHearts}/5)',
                            style: GoogleFonts.dongle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade700,
                              height: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else if (reward.heartCapReached) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Bạn đã nhận tối đa 2 tim miễn phí từ ôn tập hôm nay.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dongle(
                      fontSize: 22,
                      color: Colors.orange.shade800,
                      height: 1.1,
                    ),
                  ),
                ] else if (widget.forHeartRecovery && !reward.passed) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Đạt từ 70% trở lên để nhận +1 tim miễn phí nhé!',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.dongle(
                      fontSize: 22,
                      color: Colors.orange.shade800,
                      height: 1.1,
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () {
                      Navigator.of(dialogCtx).pop();
                      if (mounted) {
                        Navigator.of(context).pop(reward.heartRecovered);
                      }
                    },
                    child: Text(
                      'HOÀN THÀNH',
                      style: GoogleFonts.dongle(
                        fontSize: 28,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _summaryStat(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: GoogleFonts.dongle(
              fontSize: 42,
              fontWeight: FontWeight.bold,
              color: color,
              height: 1.0,
            ),
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: GoogleFonts.dongle(
              fontSize: 22,
              color: Colors.grey.shade600,
              height: 1.0,
            ),
          ),
        ),
      ],
    );
  }

  void _showExitConfirm() {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Dừng ôn tập?',
          style: GoogleFonts.dongle(
            fontSize: 34,
            fontWeight: FontWeight.bold,
            height: 1.0,
          ),
        ),
        content: Text(
          'Các câu bạn đã trả lời vẫn được lưu tiến độ ôn tập. Bạn muốn thoát không?',
          style: GoogleFonts.dongle(
            fontSize: 23,
            color: Colors.grey.shade700,
            height: 1.15,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: Text(
              'Ở LẠI',
              style: GoogleFonts.dongle(
                fontSize: 25,
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              if (mounted) Navigator.of(context).pop(false);
            },
            child: Text(
              'THOÁT',
              style: GoogleFonts.dongle(
                fontSize: 25,
                color: Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: const BackButton(color: AppColors.textMain),
          title: Text(
            'Ôn lại câu sai',
            style: GoogleFonts.dongle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: AppColors.textMain,
            ),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_rounded,
                    size: 64, color: Colors.grey),
                const SizedBox(height: 12),
                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                    fontSize: 25,
                    color: Colors.grey.shade700,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _loadQueue,
                  child: Text(
                    'THỬ LẠI',
                    style: GoogleFonts.dongle(
                      fontSize: 26,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return _buildEmptyState();
    }

    final currentItem = _items[_currentIndex];
    final currentQ = currentItem.question;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _showExitConfirm();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          titleSpacing: 0,
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.grey),
            onPressed: _showExitConfirm,
          ),
          title: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              children: [
                Expanded(
                  child: LinearPercentIndicator(
                    padding: EdgeInsets.zero,
                    lineHeight: 12.0,
                    percent: (_currentIndex + 1) / _items.length,
                    progressColor:
                        _inRemediationRound ? Colors.orange : Colors.indigo,
                    backgroundColor: Colors.grey.shade200,
                    barRadius: const Radius.circular(10),
                    animation: true,
                    animateFromLastPercent: true,
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 148),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.shield_rounded,
                              color: Colors.teal.shade600, size: 15),
                          const SizedBox(width: 4),
                          Text(
                            'Không mất tim',
                            maxLines: 1,
                            style: GoogleFonts.dongle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: Colors.teal.shade800,
                              height: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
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
                    if (_inRemediationRound) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.orange.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.refresh_rounded,
                                color: Colors.orange.shade800, size: 20),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Cùng sửa lại câu vừa sai (${_currentIndex + 1}/${_items.length})',
                                style: GoogleFonts.dongle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange.shade900,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ] else ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Câu ${_currentIndex + 1} / ${_items.length}',
                            style: GoogleFonts.dongle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey.shade700,
                              height: 1.0,
                            ),
                          ),
                          if (!_sessionHasDueItems)
                            _metaChip(
                              'Luyện thêm',
                              Colors.teal.shade50,
                              Colors.teal.shade800,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _metaChip(
                        'Chủ đề: ${currentItem.unitTitle}',
                        Colors.indigo.shade50,
                        Colors.indigo.shade700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (currentItem.isSpeaking &&
                        currentItem.speakingChallenge != null)
                      SpeakingPracticeCard(
                        key: ValueKey(
                            'srs_${currentItem.questionId}_$_currentIndex'),
                        challenge: currentItem.speakingChallenge!,
                        recognizer: widget.speechRecognizer,
                        onSpeakSample: _speakWithRate,
                        onEvaluated: _onSrsSpeakingEvaluated,
                        onSkip: _skipSrsSpeakingItem,
                        showSkipButton: true,
                        skipButtonLabel: 'Chưa tiện nói (Để lần sau)',
                        showNoHeartLossBadge: false,
                        isLocked: _isChecked || _submitting,
                      )
                    else ...[
                      if (currentQ.type == QuestionType.listening)
                        GestureDetector(
                          onTap: () => _speak(currentQ.questionText),
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.indigo,
                              borderRadius: BorderRadius.circular(16),
                            ),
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
                      const SizedBox(height: 28),
                      if (currentQ.type == QuestionType.multipleChoice ||
                          currentQ.type == QuestionType.listening)
                        _buildMultipleChoiceArea(currentQ)
                      else if (currentQ.type == QuestionType.arrange)
                        _buildArrangeArea()
                      else
                        _buildTypingArea(),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                height: 54,
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: currentItem.isSpeaking
                        ? Colors.orange.shade700
                        : Colors.indigo,
                    disabledBackgroundColor: Colors.grey.shade300,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: _canSubmit() ? 4 : 0,
                  ),
                  onPressed: _canSubmit() ? _checkCurrentAnswer : null,
                  child: _submitting
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            currentItem.isSpeaking
                                ? (_speakingEvaluated && !_speakingPassedLocally
                                    ? 'CHƯA ĐẠT • TIẾP TỤC'
                                    : 'BẤM MICRO ĐỂ ÔN PHÁT ÂM')
                                : 'KIỂM TRA',
                            maxLines: 1,
                            style: GoogleFonts.dongle(
                              fontSize: currentItem.isSpeaking ? 26 : 30,
                              color: _canSubmit() ? Colors.white : Colors.grey,
                              fontWeight: FontWeight.bold,
                            ),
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

  Widget _buildEmptyState() {
    final bool hasUpcoming = _summary.upcomingCount > 0 && !_includeUpcoming;
    final bool allMastered =
        _summary.activeCount == 0 && _summary.masteredCount > 0;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const BackButton(color: AppColors.textMain),
        title: Text(
          'Ôn lại câu sai',
          style: GoogleFonts.dongle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: AppColors.textMain,
          ),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasUpcoming || allMastered
                    ? Icons.check_circle_outline_rounded
                    : Icons.auto_awesome_rounded,
                size: 80,
                color: hasUpcoming || allMastered
                    ? Colors.green
                    : AppColors.primary,
              ),
              const SizedBox(height: 16),
              Text(
                allMastered
                    ? 'Bạn đã nhớ vững toàn bộ câu sai!'
                    : (hasUpcoming
                        ? 'Đã hoàn thành lượt ôn hôm nay!'
                        : 'Chưa có lỗi sai nào cần ôn!'),
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 36,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMain,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                allMastered
                    ? 'Tuyệt vời! Bạn đã ôn vững tất cả ${_summary.masteredCount} câu từng làm sai trước đây.'
                    : (hasUpcoming
                        ? 'Còn ${_summary.upcomingCount} câu chờ lịch nhắc lại (sau ${_summary.daysUntilNextDue()} ngày). Bạn có thể luyện thêm tự do ngay bây giờ nếu muốn.'
                        : 'Mỗi khi làm sai trong bài kiểm tra, câu hỏi sẽ tự động được lưu vào đây để bạn ôn lại cho nhớ chắc hơn.'),
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 24,
                  color: Colors.grey.shade600,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 24),
              if (hasUpcoming) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.indigo,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: () {
                      setState(() => _includeUpcoming = true);
                      _loadQueue();
                    },
                    child: Text(
                      'LUYỆN THÊM NGAY',
                      style: GoogleFonts.dongle(
                        fontSize: 28,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(
                    'QUAY LẠI',
                    style: GoogleFonts.dongle(
                      fontSize: 26,
                      color: AppColors.textMain,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaChip(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: GoogleFonts.dongle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: fg,
          height: 1.0,
        ),
      ),
    );
  }

  Widget _buildMultipleChoiceArea(QuestionModel q) {
    final options = q.options ?? const <String>[];
    return Column(
      children: options.map((option) {
        final isSelected = _selectedAnswer == option;
        return GestureDetector(
          onTap:
              _isChecked ? null : () => setState(() => _selectedAnswer = option),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: isSelected
                  ? Colors.indigo.withValues(alpha: 0.08)
                  : Colors.white,
              border: Border.all(
                color: isSelected ? Colors.indigo : Colors.grey.shade300,
                width: isSelected ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    option,
                    style: GoogleFonts.dongle(
                      fontSize: 26,
                      color: isSelected ? Colors.indigo : Colors.black87,
                    ),
                  ),
                ),
                if (isSelected)
                  const Icon(Icons.check_circle, color: Colors.indigo),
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
        hintText: 'Nhập đáp án tại đây...',
        hintStyle: GoogleFonts.dongle(fontSize: 26, color: Colors.grey),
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
              bottom: BorderSide(color: Colors.grey.shade300, width: 2),
            ),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _arrangeSelectedWords.asMap().entries.map((entry) {
              return ActionChip(
                label:
                    Text(entry.value, style: GoogleFonts.dongle(fontSize: 24)),
                backgroundColor: Colors.white,
                side: BorderSide(color: Colors.grey.shade300),
                onPressed: _isChecked
                    ? null
                    : () {
                        setState(() {
                          final word =
                              _arrangeSelectedWords.removeAt(entry.key);
                          _arrangeAvailableWords.add(word);
                        });
                      },
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 32),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: _arrangeAvailableWords.asMap().entries.map((entry) {
            return ActionChip(
              label: Text(entry.value, style: GoogleFonts.dongle(fontSize: 24)),
              backgroundColor: Colors.white,
              elevation: 2,
              side: BorderSide(color: Colors.grey.shade300),
              onPressed: _isChecked
                  ? null
                  : () {
                      setState(() {
                        final word = _arrangeAvailableWords.removeAt(entry.key);
                        _arrangeSelectedWords.add(word);
                      });
                    },
            );
          }).toList(),
        ),
      ],
    );
  }
}
