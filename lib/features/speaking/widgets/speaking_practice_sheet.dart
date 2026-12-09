import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/features/learn/models/vocab_model.dart';
import '../models/speaking_models.dart';
import '../services/speech_service.dart';
import 'speaking_practice_card.dart';

/// Bottom sheet luyện phát âm ngay trên thẻ Flashcard từ vựng:
/// cho phép chuyển nhanh giữa đọc "Từ vựng" và đọc "Câu ví dụ".
class SpeakingPracticeSheet extends StatefulWidget {
  final VocabModel vocab;
  final bool initialPracticeSentence;
  final SpeechRecognizerAdapter? recognizer;
  final Future<void> Function(String text, {bool slow})? onSpeakSample;

  const SpeakingPracticeSheet({
    super.key,
    required this.vocab,
    this.initialPracticeSentence = false,
    this.recognizer,
    this.onSpeakSample,
  });

  @override
  State<SpeakingPracticeSheet> createState() => _SpeakingPracticeSheetState();
}

class _SpeakingPracticeSheetState extends State<SpeakingPracticeSheet> {
  late bool _practiceSentence =
      widget.initialPracticeSentence && widget.vocab.exampleSentence.trim().isNotEmpty;

  bool get _hasSentence => widget.vocab.exampleSentence.trim().isNotEmpty;

  SpeakingChallenge get _currentChallenge {
    if (_practiceSentence && _hasSentence) {
      return SpeakingChallenge(
        id: 'flashcard_sentence_${widget.vocab.id}',
        targetText: widget.vocab.exampleSentence.trim(),
        pronunciation: null,
        meaning: '${widget.vocab.word} — ${widget.vocab.meaning}',
        focusWord: widget.vocab.word,
        isSentence: true,
      );
    }
    return SpeakingChallenge(
      id: 'flashcard_word_${widget.vocab.id}',
      targetText: widget.vocab.word.trim(),
      pronunciation: widget.vocab.pronunciation.trim().isEmpty
          ? null
          : widget.vocab.pronunciation.trim(),
      meaning: widget.vocab.meaning.trim(),
      focusWord: widget.vocab.word,
      isSentence: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Tập đọc phát âm',
                      style: GoogleFonts.dongle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textMain,
                        height: 1.0,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.grey),
                  ),
                ],
              ),
              if (_hasSentence) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _modeTab(
                        label: 'Đọc từ vựng',
                        selected: !_practiceSentence,
                        onTap: () => setState(() => _practiceSentence = false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _modeTab(
                        label: 'Đọc câu ví dụ',
                        selected: _practiceSentence,
                        onTap: () => setState(() => _practiceSentence = true),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              SpeakingPracticeCard(
                challenge: _currentChallenge,
                recognizer: widget.recognizer,
                onSpeakSample: widget.onSpeakSample,
                showSkipButton: false,
                showNoHeartLossBadge: false,
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 46,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    side: BorderSide(color: Colors.grey.shade300),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'XONG',
                    style: GoogleFonts.dongle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textMain,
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

  Widget _modeTab({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: GoogleFonts.dongle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
            color: selected ? Colors.white : Colors.grey.shade700,
            height: 1.0,
          ),
        ),
      ),
    );
  }
}
