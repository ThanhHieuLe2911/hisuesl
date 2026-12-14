<?php
require_once __DIR__ . '/ContentRules.php';
require_once __DIR__ . '/QuizGradingService.php';
require_once __DIR__ . '/RateLimiter.php';
require_once __DIR__ . '/SpeakingGradingService.php';

/**
 * Implicit SM-2 / Leitner Spaced Repetition System (SRS) engine backed by
 * `user_mistakes`.
 *
 * Business rules enforced authoritatively on server:
 * 1. Lifecycle graduation: rows reaching (correct_streak >= 3 AND interval_days >= 14)
 *    are `mastered` and graduate out of the active review queue (`due_count`,
 *    `upcoming_count`, `active_count`), while staying in DB for analytics.
 *    Missing the same question later in a Quiz resets streak=0 & interval=1.
 * 2. Anti-bypass SM-2 spacing: answering correctly BEFORE `next_review_at`
 *    (`review_mode = 'early'`) does NOT advance streak/interval. Answering
 *    wrongly early STILL resets interval=1 because the learner forgot early.
 * 3. Immediate remediation (`is_retry = true`): grades authoritatively for
 *    in-session correction without mutating the 1-day SM-2 schedule set on miss.
 * 4. Daily free-heart recovery cap: max 2 hearts/day via `api_rate_limits`.
 */
final class SrsService {
    public const MAX_DAILY_HEART_RECOVERIES = 2;
    private const MASTERED_SQL = '(m.correct_streak >= 3 AND m.interval_days >= 14)';

    private static function heartBucketKey(string $uid): string {
        return 'srs_heart:' . $uid . ':' . date('Y-m-d');
    }

    public static function heartRecoveryStatus(PDO $db, string $uid): array {
        return RateLimiter::status(
            $db,
            self::heartBucketKey($uid),
            self::MAX_DAILY_HEART_RECOVERIES,
            86400
        );
    }

    public static function claimDailyHeartRecovery(PDO $db, string $uid): array {
        $bucket = self::heartBucketKey($uid);
        $status = RateLimiter::status($db, $bucket, self::MAX_DAILY_HEART_RECOVERIES, 86400);
        if ($status['remaining'] <= 0) {
            return [
                'allowed' => false,
                'used' => $status['used'],
                'limit' => $status['limit'],
                'remaining' => 0,
                'message' => 'Bạn đã nhận tối đa ' . self::MAX_DAILY_HEART_RECOVERIES . ' tim miễn phí từ ôn tập hôm nay.',
            ];
        }

        try {
            RateLimiter::check(
                $db,
                $bucket,
                self::MAX_DAILY_HEART_RECOVERIES,
                86400,
                'Bạn đã nhận tối đa ' . self::MAX_DAILY_HEART_RECOVERIES . ' tim miễn phí từ ôn tập hôm nay.'
            );
        } catch (RuntimeException $e) {
            $after = RateLimiter::status($db, $bucket, self::MAX_DAILY_HEART_RECOVERIES, 86400);
            return [
                'allowed' => false,
                'used' => $after['used'],
                'limit' => $after['limit'],
                'remaining' => 0,
                'message' => $e->getMessage(),
            ];
        }

        $after = RateLimiter::status($db, $bucket, self::MAX_DAILY_HEART_RECOVERIES, 86400);
        return [
            'allowed' => true,
            'used' => $after['used'],
            'limit' => $after['limit'],
            'remaining' => $after['remaining'],
        ];
    }

    public static function summary(PDO $db, string $uid): array {
        $mastered = self::MASTERED_SQL;
        $stmt = $db->prepare("SELECT
                COUNT(*) AS total_mistakes,
                SUM(CASE WHEN NOT {$mastered} THEN 1 ELSE 0 END) AS active_count,
                SUM(CASE WHEN NOT {$mastered} AND (m.next_review_at IS NULL OR m.next_review_at <= NOW()) THEN 1 ELSE 0 END) AS due_count,
                SUM(CASE WHEN NOT {$mastered} AND m.next_review_at > NOW() THEN 1 ELSE 0 END) AS upcoming_count,
                SUM(CASE WHEN {$mastered} THEN 1 ELSE 0 END) AS mastered_count,
                MIN(CASE WHEN NOT {$mastered} AND m.next_review_at > NOW() THEN m.next_review_at ELSE NULL END) AS next_due_at
            FROM user_mistakes m
            LEFT JOIN questions q ON q.id = m.question_id
            LEFT JOIN vocabularies v
                ON LEFT(m.question_id, 3) IN ('sw_', 'ss_') AND v.id = SUBSTRING(m.question_id, 4)
            WHERE m.user_uid = ? AND (q.id IS NOT NULL OR v.id IS NOT NULL)");
        $stmt->execute([$uid]);
        $row = $stmt->fetch() ?: [];
        $heartQuota = self::heartRecoveryStatus($db, $uid);

        return [
            'total_mistakes' => (int) ($row['total_mistakes'] ?? 0),
            'active_count' => (int) ($row['active_count'] ?? 0),
            'due_count' => (int) ($row['due_count'] ?? 0),
            'upcoming_count' => (int) ($row['upcoming_count'] ?? 0),
            'mastered_count' => (int) ($row['mastered_count'] ?? 0),
            'next_due_at' => $row['next_due_at'] !== null ? (string) $row['next_due_at'] : null,
            'heart_recoveries_today' => (int) $heartQuota['used'],
            'heart_recovery_limit' => (int) $heartQuota['limit'],
            'can_recover_heart' => $heartQuota['remaining'] > 0,
        ];
    }

    public static function masteryStage(int $correctStreak, int $intervalDays): string {
        if ($correctStreak >= 3 && $intervalDays >= 14) {
            return 'mastered';
        }
        if ($correctStreak >= 1) {
            return 'reviewing';
        }
        return 'learning';
    }

    public static function queue(PDO $db, string $uid, int $limit = 10, bool $includeUpcoming = false, bool $excludeSpeaking = false): array {
        $limit = max(1, min(30, $limit));
        $summary = self::summary($db, $uid);

        $mastered = self::MASTERED_SQL;
        $whereDue = $includeUpcoming ? '' : ' AND (m.next_review_at IS NULL OR m.next_review_at <= NOW())';
        $whereType = $excludeSpeaking
            ? " AND LEFT(m.question_id, 3) NOT IN ('sw_', 'ss_') AND q.id IS NOT NULL"
            : ' AND (q.id IS NOT NULL OR v.id IS NOT NULL)';
        $sql = "SELECT m.question_id, m.unit_id, m.cefr_level, m.wrong_count, m.correct_streak,
                       m.ease_factor, m.interval_days, m.next_review_at, m.last_wrong_at,
                       (m.next_review_at IS NULL OR m.next_review_at <= NOW()) AS is_due,
                       q.type AS q_type, q.question_text, q.options,
                       v.id AS v_id, v.word AS v_word, v.meaning AS v_meaning,
                       v.pronunciation AS v_pronunciation, v.example_sentence AS v_example,
                       t.title AS unit_title
                FROM user_mistakes m
                LEFT JOIN questions q ON q.id = m.question_id
                LEFT JOIN vocabularies v
                    ON LEFT(m.question_id, 3) IN ('sw_', 'ss_') AND v.id = SUBSTRING(m.question_id, 4)
                LEFT JOIN topics t ON t.id = m.unit_id
                WHERE m.user_uid = ?" . $whereType . " AND NOT {$mastered}" . $whereDue . '
                ORDER BY is_due DESC, m.next_review_at ASC, m.wrong_count DESC
                LIMIT ' . $limit;

        $stmt = $db->prepare($sql);
        $stmt->execute([$uid]);
        $rows = $stmt->fetchAll();

        $items = [];
        foreach ($rows as $r) {
            $streak = (int) $r['correct_streak'];
            $interval = (int) $r['interval_days'];
            $qId = (string) $r['question_id'];

            if ($r['q_type'] !== null) {
                $items[] = [
                    'question_id' => $qId,
                    'unit_id' => (int) $r['unit_id'],
                    'unit_title' => (string) ($r['unit_title'] ?? ('Unit ' . (int) $r['unit_id'])),
                    'cefr_level' => (string) $r['cefr_level'],
                    'wrong_count' => (int) $r['wrong_count'],
                    'correct_streak' => $streak,
                    'ease_factor' => round((float) $r['ease_factor'], 2),
                    'interval_days' => $interval,
                    'next_review_at' => $r['next_review_at'] !== null ? (string) $r['next_review_at'] : null,
                    'last_wrong_at' => $r['last_wrong_at'] !== null ? (string) $r['last_wrong_at'] : null,
                    'is_due' => (int) $r['is_due'] === 1,
                    'mastery_stage' => self::masteryStage($streak, $interval),
                    'type' => (string) $r['q_type'],
                    'question_text' => (string) $r['question_text'],
                    'options' => $r['options'] === null ? null : json_decode((string) $r['options'], true),
                ];
            } elseif ($r['v_id'] !== null) {
                $word = trim((string) ($r['v_word'] ?? ''));
                $example = trim((string) ($r['v_example'] ?? ''));
                $isSentence = str_starts_with($qId, 'ss_') && $example !== '';
                $targetText = $isSentence ? $example : $word;
                $rawMeaning = trim((string) ($r['v_meaning'] ?? ''));
                $displayMeaning = ($isSentence && $word !== '' && $rawMeaning !== '')
                    ? "{$word} — {$rawMeaning}"
                    : $rawMeaning;
                $ipa = trim((string) ($r['v_pronunciation'] ?? ''));

                $items[] = [
                    'question_id' => $qId,
                    'unit_id' => (int) $r['unit_id'],
                    'unit_title' => (string) ($r['unit_title'] ?? ('Unit ' . (int) $r['unit_id'])),
                    'cefr_level' => (string) $r['cefr_level'],
                    'wrong_count' => (int) $r['wrong_count'],
                    'correct_streak' => $streak,
                    'ease_factor' => round((float) $r['ease_factor'], 2),
                    'interval_days' => $interval,
                    'next_review_at' => $r['next_review_at'] !== null ? (string) $r['next_review_at'] : null,
                    'last_wrong_at' => $r['last_wrong_at'] !== null ? (string) $r['last_wrong_at'] : null,
                    'is_due' => (int) $r['is_due'] === 1,
                    'mastery_stage' => self::masteryStage($streak, $interval),
                    'type' => 'speaking',
                    'question_text' => $targetText,
                    'options' => null,
                    'speaking' => [
                        'vocab_id' => (string) $r['v_id'],
                        'target_text' => $targetText,
                        'pronunciation' => $ipa !== '' ? $ipa : null,
                        'meaning' => $displayMeaning !== '' ? $displayMeaning : null,
                        'focus_word' => $word !== '' ? $word : null,
                        'is_sentence' => $isSentence,
                    ],
                ];
            }
        }

        return [
            'summary' => $summary,
            'items' => $items,
        ];
    }

    /**
     * Authoritatively checks one SRS review answer and updates SM-2 / Leitner
     * interval, ease_factor, correct_streak, and next_review_at in MySQL.
     *
     * - When `$isRetry === true` (in-session remediation after a miss), grades
     *   authoritatively without mutating the 1-day SM-2 schedule.
     * - When answering correctly BEFORE `next_review_at` (`is_due === false`),
     *   preserves SM-2 streak & interval so early practice cannot bypass spacing.
     * - When answering WRONGLY (due or early), always resets streak=0 & interval=1.
     */
    public static function submitReview(PDO $db, string $uid, string $questionId, $submitted, bool $isRetry = false): array {
        $qId = ContentRules::contentId($questionId);
        $scorePercent = null;

        if (SpeakingGradingService::parseSpeakingId($qId) !== null) {
            $challenge = SpeakingGradingService::resolveChallenge($db, $qId);
            if (!$challenge) {
                throw new RuntimeException('Không tìm thấy câu phát âm ôn tập.', 404);
            }
            $spoken = is_scalar($submitted) ? trim((string) $submitted) : '';
            $eval = SpeakingGradingService::evaluatePronunciation($challenge['target_text'], $spoken);
            $isCorrect = $eval['passed'];
            $scorePercent = $eval['percentage'];
            $displayAnswer = $challenge['target_text'];
            $explanation = SpeakingGradingService::buildExplanation($challenge);
            $unitId = (int) $challenge['unit_id'];
            $cefrLevel = (string) ($challenge['cefr_level'] ?: 'A1');
            $qType = 'speaking';
        } else {
            $qStmt = $db->prepare('SELECT * FROM questions WHERE id = ?');
            $qStmt->execute([$qId]);
            $qRow = $qStmt->fetch();
            if (!$qRow) {
                throw new RuntimeException('Không tìm thấy câu hỏi ôn tập.', 404);
            }

            $q = ContentRules::questionForApi($qRow);
            $isCorrect = QuizGradingService::evaluateAnswer($q, $submitted);
            $displayAnswer = QuizGradingService::displayAnswer($q);
            $explanation = QuizGradingService::buildExplanation($db, $q);
            $unitId = (int) $q['unit_id'];
            $cefrLevel = (string) ($q['cefr_level'] ?? 'A1');
            $qType = (string) $q['type'];
        }

        $scheduleUpdated = true;
        $reviewMode = 'due';
        $wasDue = true;

        $db->beginTransaction();
        try {
            $mStmt = $db->prepare('SELECT id, wrong_count, correct_streak, ease_factor, interval_days,
                    next_review_at, (next_review_at IS NULL OR next_review_at <= NOW()) AS is_due
                FROM user_mistakes WHERE user_uid = ? AND question_id = ? FOR UPDATE');
            $mStmt->execute([$uid, $qId]);
            $m = $mStmt->fetch();

            if (!$m) {
                if ($isCorrect) {
                    $wrongCount = 0;
                    $nextStreak = 1;
                    $nextEase = 2.50;
                    $nextInterval = 3;
                } else {
                    $wrongCount = 1;
                    $nextStreak = 0;
                    $nextEase = 2.30;
                    $nextInterval = 1;
                }
                $db->prepare('INSERT INTO user_mistakes
                    (user_uid, question_id, unit_id, cefr_level, wrong_count, correct_streak, ease_factor, interval_days, next_review_at, last_wrong_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL ? DAY), NOW())')
                    ->execute([$uid, $qId, $unitId, $cefrLevel, $wrongCount, $nextStreak, $nextEase, $nextInterval, $nextInterval]);
            } elseif ($isRetry) {
                // In-session remediation round: preserve schedule set by the first-attempt miss
                $wrongCount = (int) $m['wrong_count'];
                $nextStreak = (int) $m['correct_streak'];
                $nextEase = round((float) $m['ease_factor'], 2);
                $nextInterval = max(1, (int) $m['interval_days']);
                $scheduleUpdated = false;
                $reviewMode = 'retry';
                $wasDue = false;
            } elseif ($isCorrect) {
                $wasDue = (int) ($m['is_due'] ?? 0) === 1;
                $wrongCount = (int) $m['wrong_count'];
                if ($wasDue) {
                    $nextStreak = (int) $m['correct_streak'] + 1;
                    $nextEase = round(min(2.80, (float) $m['ease_factor'] + 0.10), 2);
                    $prevInterval = max(1, (int) $m['interval_days']);
                    $nextInterval = match (true) {
                        $nextStreak === 1 => 3,
                        $nextStreak === 2 => 7,
                        default => min(60, max(14, (int) round($prevInterval * $nextEase))),
                    };
                    $db->prepare('UPDATE user_mistakes
                        SET correct_streak = ?,
                            ease_factor = ?,
                            interval_days = ?,
                            next_review_at = DATE_ADD(NOW(), INTERVAL ? DAY)
                        WHERE id = ?')
                        ->execute([$nextStreak, $nextEase, $nextInterval, $nextInterval, $m['id']]);
                    $reviewMode = 'due';
                    $scheduleUpdated = true;
                } else {
                    // Early practice before next_review_at: preserve SM-2 spacing (anti-bypass)
                    $nextStreak = (int) $m['correct_streak'];
                    $nextEase = round((float) $m['ease_factor'], 2);
                    $nextInterval = max(1, (int) $m['interval_days']);
                    $reviewMode = 'early';
                    $scheduleUpdated = false;
                }
            } else {
                // Wrong answer (whether due or early): learner forgot, reset to 1 day
                $wasDue = (int) ($m['is_due'] ?? 0) === 1;
                $wrongCount = (int) $m['wrong_count'] + 1;
                $nextStreak = 0;
                $nextEase = round(max(1.30, (float) $m['ease_factor'] - 0.20), 2);
                $nextInterval = 1;
                $db->prepare('UPDATE user_mistakes
                    SET wrong_count = ?,
                        correct_streak = 0,
                        ease_factor = ?,
                        interval_days = 1,
                        next_review_at = DATE_ADD(NOW(), INTERVAL 1 DAY),
                        last_wrong_at = NOW()
                    WHERE id = ?')
                    ->execute([$wrongCount, $nextEase, $m['id']]);
                $reviewMode = $wasDue ? 'due' : 'early';
                $scheduleUpdated = true;
            }

            $nextAtStmt = $db->prepare('SELECT next_review_at FROM user_mistakes WHERE user_uid = ? AND question_id = ?');
            $nextAtStmt->execute([$uid, $qId]);
            $nextReviewAt = (string) ($nextAtStmt->fetchColumn() ?: '');

            $db->prepare('UPDATE app_users SET last_active_at = NOW() WHERE uid = ?')->execute([$uid]);

            $db->commit();
        } catch (Throwable $e) {
            if ($db->inTransaction()) $db->rollBack();
            throw $e;
        }

        $payload = [
            'question_id' => $qId,
            'type' => $qType,
            'is_correct' => $isCorrect,
            'display_answer' => $displayAnswer,
            'explanation' => $explanation,
            'schedule_updated' => $scheduleUpdated,
            'review_mode' => $reviewMode,
            'was_due' => $wasDue,
            'srs' => [
                'wrong_count' => $wrongCount,
                'correct_streak' => $nextStreak,
                'ease_factor' => $nextEase,
                'interval_days' => $nextInterval,
                'next_review_at' => $nextReviewAt,
                'mastery_stage' => self::masteryStage($nextStreak, $nextInterval),
            ],
        ];
        if ($scorePercent !== null) {
            $payload['score_percent'] = $scorePercent;
        }
        return $payload;
    }
}
