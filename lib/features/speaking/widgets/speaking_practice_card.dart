import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/widgets/ipa_text.dart';
import '../models/speaking_models.dart';
import '../services/pronunciation_evaluator.dart';
import '../services/speech_service.dart';

/// Thẻ luyện nói dùng chung cho Quiz, Flashcard và Ôn lại câu sai:
/// - Nghe giọng đọc mẫu tốc độ thường / chậm.
/// - Thu âm miễn phí qua `speech_to_text`, hiển thị lời đọc trực tiếp.
/// - Tô màu từng từ (xanh lá = đạt, đỏ = cần đọc lại), phản hồi % gọn gàng.
/// - Hỗ trợ giới hạn số lần thử (ví dụ tối đa 2 lần trong Quiz) và nút bỏ qua.
class SpeakingPracticeCard extends StatefulWidget {
  final SpeakingChallenge challenge;
  final SpeechRecognizerAdapter? recognizer;
  final Future<void> Function(String text, {bool slow})? onSpeakSample;
  final void Function(PronunciationEvaluation evaluation)? onEvaluated;
  final VoidCallback? onSkip;
  final bool showSkipButton;
  final String? skipButtonLabel;
  final bool showNoHeartLossBadge;
  final int? maxAttempts;
  final int attemptsUsed;
  final bool isLocked;

  const SpeakingPracticeCard({
    super.key,
    required this.challenge,
    this.recognizer,
    this.onSpeakSample,
    this.onEvaluated,
    this.onSkip,
    this.showSkipButton = false,
    this.skipButtonLabel,
    this.showNoHeartLossBadge = false,
    this.maxAttempts,
    this.attemptsUsed = 0,
    this.isLocked = false,
  });

  @override
  State<SpeakingPracticeCard> createState() => _SpeakingPracticeCardState();
}

class _SpeakingPracticeCardState extends State<SpeakingPracticeCard> {
  late final SpeechRecognizerAdapter _recognizer =
      widget.recognizer ?? DeviceSpeechRecognizerAdapter();
  FlutterTts? _ownedTts;

  bool _isListening = false;
  bool _isInitializing = false;
  int _listenSessionId = 0;
  bool _sessionEvaluated = false;
  bool _sessionStarted = false;
  String _liveTranscript = '';
  String? _errorMessage;
  PronunciationEvaluation? _evaluation;

  @override
  void didUpdateWidget(covariant SpeakingPracticeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.challenge.id != widget.challenge.id ||
        oldWidget.challenge.targetText != widget.challenge.targetText) {
      _listenSessionId++;
      _sessionEvaluated = true;
      _sessionStarted = false;
      _recognizer.cancel();
      setState(() {
        _isListening = false;
        _isInitializing = false;
        _liveTranscript = '';
        _errorMessage = null;
        _evaluation = null;
      });
    }
  }

  @override
  void dispose() {
    _listenSessionId++;
    _sessionEvaluated = true;
    _recognizer.cancel();
    _ownedTts?.stop();
    super.dispose();
  }

  Future<void> _playSample({bool slow = false}) async {
    if (_isListening) {
      _listenSessionId++;
      _sessionEvaluated = true;
      _sessionStarted = false;
      await _recognizer.cancel();
      if (mounted) setState(() => _isListening = false);
    }

    if (widget.onSpeakSample != null) {
      await widget.onSpeakSample!(widget.challenge.targetText, slow: slow);
      return;
    }

    try {
      final tts = _ownedTts ??= FlutterTts();
      await tts.stop();
      await tts.setLanguage('en-US');
      await tts.setSpeechRate(slow ? 0.34 : 0.48);
      await tts.speak(widget.challenge.targetText);
    } catch (_) {}
  }

  Future<void> _toggleListening() async {
    if (_isInitializing || widget.isLocked) return;

    if (_isListening) {
      final int activeSession = _listenSessionId;
      await _recognizer.stopListening();
      if (!mounted || activeSession != _listenSessionId) return;
      setState(() => _isListening = false);
      if (!_sessionEvaluated && _liveTranscript.trim().isNotEmpty) {
        _finalizeEvaluation(_liveTranscript, sessionId: activeSession);
      }
      return;
    }

    final int sessionId = ++_listenSessionId;
    _sessionEvaluated = false;
    _sessionStarted = false;

    setState(() {
      _isInitializing = true;
      _errorMessage = null;
      _liveTranscript = '';
    });

    bool available = false;
    try {
      available = await _recognizer.initialize(
        onStatus: (status) {
          if (!mounted || sessionId != _listenSessionId) return;
          if (status == 'notListening') {
            setState(() => _isListening = false);
          } else if (status == 'done') {
            setState(() => _isListening = false);
            if (_sessionEvaluated || !_sessionStarted) return;
            if (_liveTranscript.trim().isNotEmpty) {
              _finalizeEvaluation(_liveTranscript, sessionId: sessionId);
            } else if (_evaluation == null && _errorMessage == null) {
              setState(() {
                _errorMessage =
                    'Chưa nghe rõ giọng bạn. Hãy đưa micro gần hơn và thử đọc lại nhé!';
              });
            }
          }
        },
        onError: (msg) {
          if (!mounted || sessionId != _listenSessionId || _sessionEvaluated) {
            return;
          }
          setState(() {
            _isListening = false;
            _errorMessage = msg;
          });
        },
      );
    } finally {
      if (mounted) {
        setState(() => _isInitializing = false);
      }
    }

    if (!mounted || sessionId != _listenSessionId) return;

    if (!available) {
      setState(() {
        _errorMessage = widget.showSkipButton
            ? 'Thiết bị chưa bật nhận diện giọng nói hoặc chưa cấp quyền Micro. Bạn có thể bấm bỏ qua bên dưới nhé.'
            : 'Thiết bị chưa bật nhận diện giọng nói hoặc chưa cấp quyền Micro. Hãy kiểm tra trong Cài đặt nhé.';
      });
      return;
    }

    _sessionStarted = true;
    setState(() {
      _isListening = true;
      _errorMessage = null;
      _evaluation = null;
    });

    try {
      await _recognizer.startListening(
        localeId: 'en_US',
        onResult: (words, isFinal) {
          if (!mounted || sessionId != _listenSessionId) return;
          setState(() {
            _liveTranscript = words;
            if (isFinal) {
              _isListening = false;
            }
          });
          if (isFinal && words.trim().isNotEmpty) {
            _finalizeEvaluation(words, sessionId: sessionId);
          }
        },
      );
    } catch (_) {
      if (!mounted || sessionId != _listenSessionId) return;
      setState(() {
        _isListening = false;
        _errorMessage =
            'Không thể khởi động Micro lúc này. Bạn hãy thử lại nhé.';
      });
    }
  }

  void _finalizeEvaluation(String spoken, {required int sessionId}) {
    if (sessionId != _listenSessionId ||
        _sessionEvaluated ||
        widget.isLocked) {
      return;
    }
    final trimmed = spoken.trim();
    if (trimmed.isEmpty) return;

    _sessionEvaluated = true;
    final result = PronunciationEvaluator.evaluate(
      targetText: widget.challenge.targetText,
      spokenText: trimmed,
    );
    setState(() {
      _isListening = false;
      _evaluation = result;
      _errorMessage = null;
    });
    widget.onEvaluated?.call(result);
  }

  @override
  Widget build(BuildContext context) {
    final eval = _evaluation;
    final bool hasPassed = eval?.passed == true;
    final int? remainingAttempts = widget.maxAttempts == null
        ? null
        : (widget.maxAttempts! - widget.attemptsUsed)
            .clamp(0, widget.maxAttempts!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _pillBadge(
              icon: Icons.record_voice_over_rounded,
              label: widget.challenge.isSentence
                  ? 'Đọc to câu sau'
                  : 'Đọc to từ sau',
              bg: Colors.indigo.shade50,
              fg: Colors.indigo.shade700,
            ),
            if (widget.showNoHeartLossBadge)
              _pillBadge(
                icon: Icons.shield_rounded,
                label: 'Đọc sai không mất tim',
                bg: Colors.teal.shade50,
                fg: Colors.teal.shade700,
              )
            else if (remainingAttempts != null && !hasPassed)
              _pillBadge(
                icon: remainingAttempts > 0
                    ? Icons.repeat_rounded
                    : Icons.error_outline_rounded,
                label: widget.attemptsUsed == 0
                    ? 'Tối đa ${widget.maxAttempts} lần thử'
                    : (remainingAttempts > 0
                        ? 'Còn $remainingAttempts lần thử'
                        : 'Đã hết lượt thử'),
                bg: widget.attemptsUsed == 0
                    ? Colors.teal.shade50
                    : (remainingAttempts > 0
                        ? Colors.orange.shade50
                        : Colors.red.shade50),
                fg: widget.attemptsUsed == 0
                    ? Colors.teal.shade700
                    : (remainingAttempts > 0
                        ? Colors.orange.shade800
                        : Colors.red.shade700),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // Khung câu/từ mẫu + highlight từng từ xanh/đỏ sau khi đọc
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          decoration: BoxDecoration(
            color: hasPassed
                ? Colors.green.shade50.withValues(alpha: 0.55)
                : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: hasPassed
                  ? Colors.green.shade300
                  : (_isListening ? Colors.redAccent : Colors.grey.shade200),
              width: 1.8,
            ),
          ),
          child: Column(
            children: [
              if (eval == null)
                Text(
                  widget.challenge.targetText,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                    fontSize: widget.challenge.isSentence ? 34 : 44,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMain,
                    height: 1.1,
                  ),
                )
              else
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: eval.wordResults.map((w) {
                    final Color fg = w.isMatched
                        ? Colors.green.shade800
                        : Colors.red.shade700;
                    final Color bg = w.isMatched
                        ? Colors.green.shade100
                        : Colors.red.shade100;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        w.expectedWord,
                        style: GoogleFonts.dongle(
                          fontSize: widget.challenge.isSentence ? 32 : 40,
                          fontWeight: FontWeight.bold,
                          color: fg,
                          height: 1.05,
                          decoration: w.isMatched
                              ? TextDecoration.none
                              : TextDecoration.underline,
                          decorationColor: Colors.red.shade400,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              if (widget.challenge.pronunciation != null &&
                  widget.challenge.pronunciation!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: IpaText.pure(
                    widget.challenge.pronunciation!,
                    fontSize: 16,
                    color: Colors.blueGrey.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              if (widget.challenge.meaning != null &&
                  widget.challenge.meaning!.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  widget.challenge.meaning!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                    fontSize: 22,
                    color: Colors.grey.shade600,
                    height: 1.1,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  _audioChip(
                    icon: Icons.volume_up_rounded,
                    label: 'Nghe mẫu',
                    onTap: () => _playSample(slow: false),
                  ),
                  _audioChip(
                    icon: Icons.slow_motion_video_rounded,
                    label: 'Nghe chậm',
                    onTap: () => _playSample(slow: true),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Nút Micro lớn ở trung tâm
        Center(
          child: Column(
            children: [
              GestureDetector(
                onTap: widget.isLocked ? null : _toggleListening,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: _isListening ? 86 : 78,
                  height: _isListening ? 86 : 78,
                  decoration: BoxDecoration(
                    color: _isListening
                        ? Colors.redAccent
                        : (hasPassed
                            ? Colors.green
                            : (widget.isLocked
                                ? Colors.grey.shade400
                                : AppColors.primary)),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (_isListening
                                ? Colors.redAccent
                                : (hasPassed
                                    ? Colors.green
                                    : (widget.isLocked
                                        ? Colors.grey
                                        : AppColors.primary)))
                            .withValues(alpha: 0.35),
                        blurRadius: _isListening ? 20 : 12,
                        spreadRadius: _isListening ? 4 : 1,
                      ),
                    ],
                  ),
                  child: _isInitializing
                      ? const Padding(
                          padding: EdgeInsets.all(22),
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 3,
                          ),
                        )
                      : Icon(
                          _isListening
                              ? Icons.stop_rounded
                              : (hasPassed
                                  ? Icons.check_rounded
                                  : (widget.isLocked
                                      ? Icons.mic_off_rounded
                                      : Icons.mic_rounded)),
                          color: Colors.white,
                          size: 38,
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isListening
                    ? 'Đang nghe... Bấm lại để dừng'
                    : (widget.isLocked && !hasPassed
                        ? 'Đã hết lượt thử cho câu này'
                        : (eval == null
                            ? 'Bấm vào Micro và đọc to bằng tiếng Anh'
                            : (hasPassed
                                ? (widget.isLocked
                                    ? 'Bạn đã phát âm đạt!'
                                    : 'Bấm Micro nếu bạn muốn đọc lại')
                                : 'Bấm Micro để thử đọc lại'))),
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 22,
                  color:
                      _isListening ? Colors.redAccent : Colors.grey.shade700,
                  fontWeight:
                      _isListening ? FontWeight.bold : FontWeight.normal,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),

        // Hiện lời đang nhận diện trực tiếp
        if (_liveTranscript.trim().isNotEmpty && eval == null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Bạn đang đọc: "$_liveTranscript"',
              textAlign: TextAlign.center,
              style: GoogleFonts.dongle(
                fontSize: 22,
                color: Colors.blue.shade900,
                height: 1.1,
              ),
            ),
          ),
        ],

        // Bảng phản hồi điểm phát âm
        if (eval != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color:
                  eval.passed ? Colors.green.shade50 : Colors.orange.shade50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: eval.passed
                    ? Colors.green.shade300
                    : Colors.orange.shade300,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      eval.passed
                          ? Icons.check_circle_rounded
                          : Icons.refresh_rounded,
                      color: eval.passed
                          ? Colors.green.shade700
                          : Colors.orange.shade800,
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        eval.passed
                            ? 'Đạt • ${eval.percentage}%'
                            : 'Chưa đạt • ${eval.percentage}%',
                        style: GoogleFonts.dongle(
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                          color: eval.passed
                              ? Colors.green.shade800
                              : Colors.orange.shade900,
                          height: 1.05,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  eval.feedbackLabel,
                  style: GoogleFonts.dongle(
                    fontSize: 21,
                    color: Colors.black87,
                    height: 1.1,
                  ),
                ),
                if (eval.spokenText.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Máy nghe được: "${eval.spokenText}"',
                    style: GoogleFonts.dongle(
                      fontSize: 20,
                      color: Colors.grey.shade700,
                      height: 1.1,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        // Thông báo lỗi Micro / thiết bị không hỗ trợ
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.mic_off_rounded,
                    color: Colors.amber.shade900, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _errorMessage!,
                    style: GoogleFonts.dongle(
                      fontSize: 21,
                      color: Colors.amber.shade900,
                      height: 1.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Nút bỏ qua thân thiện cho phòng yên tĩnh / máy không có Mic
        if (widget.showSkipButton &&
            widget.onSkip != null &&
            !hasPassed &&
            !widget.isLocked) ...[
          const SizedBox(height: 12),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.grey.shade700,
                  backgroundColor: Colors.grey.shade50,
                  side: BorderSide(color: Colors.grey.shade400, width: 1.4),
                  shape: const StadiumBorder(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                ),
                onPressed: () async {
                  await _recognizer.cancel();
                  widget.onSkip?.call();
                },
                icon: Icon(Icons.volume_off_rounded,
                    size: 18, color: Colors.grey.shade700),
                label: Text(
                  widget.skipButtonLabel ?? 'Hiện chưa tiện nói (Bỏ qua)',
                  style: GoogleFonts.dongle(
                    fontSize: 23,
                    color: Colors.grey.shade800,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _pillBadge({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: GoogleFonts.dongle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: fg,
                height: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _audioChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: BorderSide(color: AppColors.primary.withValues(alpha: 0.35)),
        backgroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        style: GoogleFonts.dongle(
          fontSize: 21,
          fontWeight: FontWeight.bold,
          height: 1.0,
        ),
      ),
    );
  }
}
