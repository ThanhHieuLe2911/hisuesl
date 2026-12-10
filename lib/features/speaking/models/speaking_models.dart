/// Một thử thách luyện nói (từ đơn hoặc câu tiếng Anh chuẩn).
class SpeakingChallenge {
  final String id;
  final String? vocabId;
  final String targetText;
  final String? pronunciation;
  final String? meaning;
  final String? focusWord;
  final bool isSentence;

  const SpeakingChallenge({
    required this.id,
    this.vocabId,
    required this.targetText,
    this.pronunciation,
    this.meaning,
    this.focusWord,
    this.isSentence = true,
  });
}

/// Kết quả so khớp của từng từ trong câu/từ mẫu.
class WordMatchResult {
  final String expectedWord;
  final String normalizedExpected;
  final String? matchedSpoken;
  final bool isMatched;
  final double similarity;

  const WordMatchResult({
    required this.expectedWord,
    required this.normalizedExpected,
    this.matchedSpoken,
    required this.isMatched,
    required this.similarity,
  });
}

/// Kết quả đánh giá phát âm tổng thể cho một lượt đọc.
class PronunciationEvaluation {
  static const double defaultPassThreshold = 0.75;

  final String targetText;
  final String spokenText;
  final double score;
  final bool passed;
  final List<WordMatchResult> wordResults;
  final int matchedWords;
  final int totalWords;

  const PronunciationEvaluation({
    required this.targetText,
    required this.spokenText,
    required this.score,
    required this.passed,
    required this.wordResults,
    required this.matchedWords,
    required this.totalWords,
  });

  int get percentage => (score * 100).round().clamp(0, 100);

  String get feedbackLabel {
    if (spokenText.trim().isEmpty) {
      return 'Chưa nghe rõ giọng bạn, hãy bấm Micro và đọc lại nhé!';
    }
    if (score >= 0.92) {
      return 'Phát âm rất chuẩn!';
    }
    if (passed) {
      return 'Tốt lắm, bạn đã đọc đạt!';
    }
    if (score >= 0.50) {
      return 'Gần đúng rồi, chú ý các từ màu đỏ nhé!';
    }
    return 'Chưa khớp lắm, nghe mẫu rồi đọc chậm lại nhé!';
  }
}
