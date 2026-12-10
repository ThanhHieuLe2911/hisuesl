import 'package:hisuesl/features/learn/models/question_model.dart';
import 'package:hisuesl/features/speaking/models/speaking_models.dart';

class SrsSummary {
  final int totalMistakes;
  final int dueCount;
  final int masteredCount;
  final DateTime? nextDueAt;

  const SrsSummary({
    required this.totalMistakes,
    required this.dueCount,
    required this.masteredCount,
    this.nextDueAt,
  });

  static const empty = SrsSummary(
    totalMistakes: 0,
    dueCount: 0,
    masteredCount: 0,
  );

  factory SrsSummary.fromJson(Map<String, dynamic> json) {
    final rawNext = json['next_due_at']?.toString();
    return SrsSummary(
      totalMistakes: (json['total_mistakes'] as num?)?.toInt() ?? 0,
      dueCount: (json['due_count'] as num?)?.toInt() ?? 0,
      masteredCount: (json['mastered_count'] as num?)?.toInt() ?? 0,
      nextDueAt: _parseServerDate(rawNext),
    );
  }
}

class SrsItem {
  final String questionId;
  final int unitId;
  final String unitTitle;
  final String cefrLevel;
  final int wrongCount;
  final int correctStreak;
  final double easeFactor;
  final int intervalDays;
  final DateTime? nextReviewAt;
  final bool isDue;
  final String masteryStage;
  final QuestionModel question;
  final SpeakingChallenge? speakingChallenge;

  bool get isSpeaking => speakingChallenge != null;

  const SrsItem({
    required this.questionId,
    required this.unitId,
    required this.unitTitle,
    required this.cefrLevel,
    required this.wrongCount,
    required this.correctStreak,
    required this.easeFactor,
    required this.intervalDays,
    required this.nextReviewAt,
    required this.isDue,
    required this.masteryStage,
    required this.question,
    this.speakingChallenge,
  });

  factory SrsItem.fromJson(Map<String, dynamic> json) {
    final questionId = json['question_id']?.toString() ?? '';
    final unitId = (json['unit_id'] as num?)?.toInt() ?? 1;
    final cefrLevel = json['cefr_level']?.toString() ?? 'A1';
    final rawType = json['type']?.toString() ?? 'multipleChoice';
    final isSpeakingItem = rawType.toLowerCase() == 'speaking' ||
        json['speaking'] is Map<String, dynamic>;

    final question = QuestionModel.fromJson({
      'id': questionId,
      'unit_id': unitId,
      'cefr_level': cefrLevel,
      'type': isSpeakingItem ? 'typing' : rawType,
      'question_text': json['question_text']?.toString() ?? '',
      'options': isSpeakingItem ? null : json['options'],
      'correct_answer': null,
    });

    SpeakingChallenge? speakingChallenge;
    final speakingRaw = json['speaking'];
    if (speakingRaw is Map<String, dynamic>) {
      final target = speakingRaw['target_text']?.toString().trim() ??
          question.questionText;
      speakingChallenge = SpeakingChallenge(
        id: questionId,
        vocabId: speakingRaw['vocab_id']?.toString(),
        targetText: target,
        pronunciation: speakingRaw['pronunciation']?.toString(),
        meaning: speakingRaw['meaning']?.toString(),
        focusWord: speakingRaw['focus_word']?.toString(),
        isSentence: speakingRaw['is_sentence'] == true,
      );
    } else if (isSpeakingItem) {
      speakingChallenge = SpeakingChallenge(
        id: questionId,
        targetText: question.questionText,
        isSentence: questionId.startsWith('ss_'),
      );
    }

    return SrsItem(
      questionId: questionId,
      unitId: unitId,
      unitTitle: json['unit_title']?.toString() ?? 'Unit $unitId',
      cefrLevel: cefrLevel,
      wrongCount: (json['wrong_count'] as num?)?.toInt() ?? 1,
      correctStreak: (json['correct_streak'] as num?)?.toInt() ?? 0,
      easeFactor: (json['ease_factor'] as num?)?.toDouble() ?? 2.30,
      intervalDays: (json['interval_days'] as num?)?.toInt() ?? 1,
      nextReviewAt: _parseServerDate(json['next_review_at']?.toString()),
      isDue: json['is_due'] == true,
      masteryStage: json['mastery_stage']?.toString() ?? 'learning',
      question: question,
      speakingChallenge: speakingChallenge,
    );
  }
}

class SrsQueueResponse {
  final SrsSummary summary;
  final List<SrsItem> items;

  const SrsQueueResponse({
    required this.summary,
    required this.items,
  });
}

class SrsReviewResult {
  final String questionId;
  final bool isCorrect;
  final String displayAnswer;
  final String explanation;
  final int wrongCount;
  final int correctStreak;
  final double easeFactor;
  final int intervalDays;
  final DateTime? nextReviewAt;
  final String masteryStage;

  const SrsReviewResult({
    required this.questionId,
    required this.isCorrect,
    required this.displayAnswer,
    required this.explanation,
    required this.wrongCount,
    required this.correctStreak,
    required this.easeFactor,
    required this.intervalDays,
    required this.nextReviewAt,
    required this.masteryStage,
  });

  factory SrsReviewResult.fromJson(Map<String, dynamic> json) {
    final srs = (json['srs'] as Map<String, dynamic>?) ?? const {};
    return SrsReviewResult(
      questionId: json['question_id']?.toString() ?? '',
      isCorrect: json['is_correct'] == true,
      displayAnswer: json['display_answer']?.toString() ?? '',
      explanation: json['explanation']?.toString() ?? '',
      wrongCount: (srs['wrong_count'] as num?)?.toInt() ?? 0,
      correctStreak: (srs['correct_streak'] as num?)?.toInt() ?? 0,
      easeFactor: (srs['ease_factor'] as num?)?.toDouble() ?? 2.30,
      intervalDays: (srs['interval_days'] as num?)?.toInt() ?? 1,
      nextReviewAt: _parseServerDate(srs['next_review_at']?.toString()),
      masteryStage: srs['mastery_stage']?.toString() ?? 'learning',
    );
  }
}

class SrsSessionReward {
  final int pointsEarned;
  final bool heartRecovered;
  final int newHearts;
  final bool passed;

  const SrsSessionReward({
    required this.pointsEarned,
    required this.heartRecovered,
    required this.newHearts,
    required this.passed,
  });
}

DateTime? _parseServerDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final normalized = raw.trim().replaceFirst(' ', 'T');
  return DateTime.tryParse(normalized);
}
