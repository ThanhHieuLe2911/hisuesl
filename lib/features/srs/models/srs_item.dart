import 'package:hisuesl/features/learn/models/question_model.dart';
import 'package:hisuesl/features/speaking/models/speaking_models.dart';

class SrsSummary {
  final int totalMistakes;
  final int activeCount;
  final int dueCount;
  final int upcomingCount;
  final int masteredCount;
  final DateTime? nextDueAt;
  final int heartRecoveriesToday;
  final int heartRecoveryLimit;
  final bool canRecoverHeart;

  const SrsSummary({
    required this.totalMistakes,
    required this.dueCount,
    required this.masteredCount,
    int? activeCount,
    int? upcomingCount,
    this.nextDueAt,
    this.heartRecoveriesToday = 0,
    this.heartRecoveryLimit = 2,
    this.canRecoverHeart = true,
  })  : activeCount = activeCount ??
            (totalMistakes > masteredCount ? totalMistakes - masteredCount : 0),
        upcomingCount = upcomingCount ??
            ((activeCount ??
                        (totalMistakes > masteredCount
                            ? totalMistakes - masteredCount
                            : 0)) >
                    dueCount
                ? (activeCount ??
                        (totalMistakes > masteredCount
                            ? totalMistakes - masteredCount
                            : 0)) -
                    dueCount
                : 0);

  static const empty = SrsSummary(
    totalMistakes: 0,
    activeCount: 0,
    dueCount: 0,
    upcomingCount: 0,
    masteredCount: 0,
  );

  int daysUntilNextDue({DateTime? now}) {
    if (nextDueAt == null) return 1;
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final targetDay =
        DateTime(nextDueAt!.year, nextDueAt!.month, nextDueAt!.day);
    final diffDays = targetDay.difference(today).inDays;
    return diffDays.clamp(1, 60);
  }

  factory SrsSummary.fromJson(Map<String, dynamic> json) {
    final rawNext = json['next_due_at']?.toString();
    final total = (json['total_mistakes'] as num?)?.toInt() ?? 0;
    final mastered = (json['mastered_count'] as num?)?.toInt() ?? 0;
    final due = (json['due_count'] as num?)?.toInt() ?? 0;
    final active = (json['active_count'] as num?)?.toInt() ??
        (total > mastered ? total - mastered : 0);
    final upcoming = (json['upcoming_count'] as num?)?.toInt() ??
        (active > due ? active - due : 0);
    final limit = (json['heart_recovery_limit'] as num?)?.toInt() ?? 2;
    final used = (json['heart_recoveries_today'] as num?)?.toInt() ?? 0;
    final canRecover = json.containsKey('can_recover_heart')
        ? json['can_recover_heart'] == true
        : used < limit;

    return SrsSummary(
      totalMistakes: total,
      activeCount: active,
      dueCount: due,
      upcomingCount: upcoming,
      masteredCount: mastered,
      nextDueAt: _parseServerDate(rawNext),
      heartRecoveriesToday: used,
      heartRecoveryLimit: limit,
      canRecoverHeart: canRecover,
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
  final bool canAdvanceNow;
  final String masteryStage;
  final QuestionModel question;
  final SpeakingChallenge? speakingChallenge;

  bool get isSpeaking => speakingChallenge != null;

  int daysUntilReview({DateTime? now}) {
    if (isDue || nextReviewAt == null) return 0;
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final targetDay =
        DateTime(nextReviewAt!.year, nextReviewAt!.month, nextReviewAt!.day);
    final diffDays = targetDay.difference(today).inDays;
    return diffDays.clamp(0, 60);
  }

  /// Human-friendly priority tier matching the 4-stage ladder (1 → 3 → 7 → 10 → 14+ days).
  String get priorityLabel {
    if (isDue) return 'Cần ôn hôm nay';
    if (correctStreak <= 0) return 'Quan trọng • 1 ngày';
    if (correctStreak == 1) return 'Đang củng cố • 3 ngày';
    if (correctStreak == 2) return 'Cần nhắc lại • 7 ngày';
    return 'Sắp nhớ vững • 10 ngày';
  }

  String get typeLabel {
    if (isSpeaking) return 'Phát âm';
    switch (question.type) {
      case QuestionType.multipleChoice:
        return 'Trắc nghiệm';
      case QuestionType.listening:
        return 'Nghe hiểu';
      case QuestionType.arrange:
        return 'Sắp xếp câu';
      case QuestionType.typing:
        return 'Điền từ';
    }
  }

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
    this.canAdvanceNow = true,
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
      canAdvanceNow: json.containsKey('can_advance_now')
          ? json['can_advance_now'] == true
          : (json['is_due'] == true ||
              ((json['correct_streak'] as num?)?.toInt() ?? 0) == 0),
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
  final bool scheduleUpdated;
  final String reviewMode;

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
    this.scheduleUpdated = true,
    this.reviewMode = 'due',
  });

  bool get isEarlyReview =>
      reviewMode == 'early' ||
      reviewMode == 'early_advance' ||
      reviewMode == 'early_cooldown';
  bool get isEarlyAdvance => reviewMode == 'early_advance';
  bool get isEarlyCooldown => reviewMode == 'early_cooldown';
  bool get isRetryReview => reviewMode == 'retry';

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
      scheduleUpdated: json['schedule_updated'] != false,
      reviewMode: json['review_mode']?.toString() ?? 'due',
    );
  }
}

class SrsSessionReward {
  final int pointsEarned;
  final bool heartRecovered;
  final int newHearts;
  final bool passed;
  final bool heartCapReached;
  final int heartRecoveriesRemaining;
  final int newDayStreak;
  final bool streakIncremented;

  const SrsSessionReward({
    required this.pointsEarned,
    required this.heartRecovered,
    required this.newHearts,
    required this.passed,
    this.heartCapReached = false,
    this.heartRecoveriesRemaining = 2,
    this.newDayStreak = 0,
    this.streakIncremented = false,
  });
}

DateTime? _parseServerDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final normalized = raw.trim().replaceFirst(' ', 'T');
  return DateTime.tryParse(normalized);
}
