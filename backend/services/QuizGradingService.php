<?php
require_once __DIR__ . '/ContentRules.php';
require_once __DIR__ . '/SpeakingGradingService.php';

/**
 * Authoritative server-side quiz grading, streak-multiplier scoring,
 * mistake/SRS tracking (user_mistakes), and daily analytics (learning_stats).
 */
final class QuizGradingService {
    public static function evaluateAnswer(array $question, $submitted): bool {
        $type = $question['type'];
        $expected = $question['correct_answer'];

        if ($type === 'arrange') {
            $expectedSentence = is_array($expected) ? implode(' ', $expected) : (string) $expected;
            if (is_array($submitted)) {
                $submittedSentence = implode(' ', array_map(static fn($v) => trim((string) $v), $submitted));
            } else {
                $submittedSentence = trim((string) $submitted);
            }
            return self::normalizeSpacing($submittedSentence) === self::normalizeSpacing($expectedSentence);
        }

        if ($type === 'typing') {
            return mb_strtolower(self::normalizeSpacing((string) $submitted))
                === mb_strtolower(self::normalizeSpacing((string) $expected));
        }

        // multipleChoice & listening: exact trimmed match
        return trim((string) $submitted) === trim((string) $expected);
    }

    public static function displayAnswer(array $question): string {
        $ans = $question['correct_answer'];
        return is_array($ans) ? implode(' ', $ans) : (string) $ans;
    }

    public static function buildExplanation(PDO $db, array $question, ?array $preloadedVocabByText = null): string {
        $stored = trim((string) ($question['explanation'] ?? ''));
        if ($stored !== '') return $stored;

        $display = self::displayAnswer($question);
        $vocab = null;
        if ($preloadedVocabByText !== null) {
            $vocab = $preloadedVocabByText[mb_strtolower($display)] ?? null;
        } else {
            // Try to enrich with matching vocabulary example from the same unit
            $stmt = $db->prepare('SELECT word, meaning, pronunciation, example_sentence FROM vocabularies
                WHERE unit_id = ? AND (LOWER(word) = LOWER(?) OR LOWER(meaning) = LOWER(?)) LIMIT 1');
            $stmt->execute([$question['unit_id'], $display, $display]);
            $vocab = $stmt->fetch() ?: null;
        }
        if ($vocab) {
            $ipa = trim((string) ($vocab['pronunciation'] ?? ''));
            $ipaText = $ipa !== '' ? " ($ipa)" : '';
            $ex = trim((string) ($vocab['example_sentence'] ?? ''));
            $exText = $ex !== '' ? " Ví dụ: \"{$ex}\"" : '';
            return "\"{$vocab['word']}\"{$ipaText} có nghĩa là \"{$vocab['meaning']}\".{$exText}";
        }

        return match ($question['type']) {
            'arrange' => "Thứ tự câu đúng là: \"{$display}\".",
            'typing' => "Chính tả đúng của từ/cụm từ là: \"{$display}\".",
            'listening' => "Nội dung nghe tương ứng với đáp án: \"{$display}\".",
            default => "Đáp án chính xác là: \"{$display}\".",
        };
    }

    public static function checkSingle(PDO $db, string $questionId, $submitted): array {
        $id = ContentRules::contentId($questionId);
        $stmt = $db->prepare('SELECT * FROM questions WHERE id = ?');
        $stmt->execute([$id]);
        $row = $stmt->fetch();
        if (!$row) {
            throw new RuntimeException('Không tìm thấy câu hỏi.', 404);
        }
        $q = ContentRules::questionForApi($row);
        $isCorrect = self::evaluateAnswer($q, $submitted);
        return [
            'question_id' => $id,
            'type' => $q['type'],
            'is_correct' => $isCorrect,
            'correct_answer' => $q['correct_answer'],
            'display_answer' => self::displayAnswer($q),
            'explanation' => self::buildExplanation($db, $q),
        ];
    }

    public static function submitQuiz(
        PDO $db,
        string $uid,
        string $attemptId,
        int $unitId,
        string $cefrLevel,
        array $answers,
        bool $forfeit = false
    ): array {
        $attemptId = trim($attemptId);
        if ($attemptId === '' || strlen($attemptId) > 64 || !preg_match('/^[a-zA-Z0-9_-]+$/', $attemptId)) {
            throw new InvalidArgumentException('attempt_id không hợp lệ.');
        }
        $cefrLevel = ContentRules::cefrLevel($cefrLevel);
        if (empty($answers) || count($answers) > 50) {
            throw new InvalidArgumentException('Danh sách câu trả lời phải có từ 1 đến 50 câu.');
        }

        // Idempotency check: if already graded for this user, return stored result
        $existingStmt = $db->prepare('SELECT * FROM quiz_logs WHERE attempt_id = ?');
        $existingStmt->execute([$attemptId]);
        $existing = $existingStmt->fetch();
        if ($existing) {
            if ($existing['user_uid'] !== $uid) {
                throw new RuntimeException('attempt_id đã tồn tại cho tài khoản khác.', 409);
            }
            return [
                'already_submitted' => true,
                'attempt_id' => $attemptId,
                'unit_id' => (int) $existing['unit_id'],
                'cefr_level' => (string) $existing['cefr_level'],
                'correct_count' => (int) $existing['correct_count'],
                'total_questions' => (int) $existing['total_questions'],
                'accuracy' => (float) $existing['accuracy'],
                'passed' => (int) $existing['passed'] === 1,
                'points_earned' => (int) $existing['points_earned'],
                'max_streak' => (int) $existing['max_streak'],
                'mistakes' => [],
            ];
        }

        // Load authoritative questions for (unit_id, cefr_level)
        $qStmt = $db->prepare('SELECT * FROM questions WHERE unit_id = ? AND cefr_level = ?');
        $qStmt->execute([$unitId, $cefrLevel]);
        $byId = [];
        foreach ($qStmt->fetchAll() as $row) {
            $byId[$row['id']] = ContentRules::questionForApi($row);
        }
        if (empty($byId)) {
            throw new RuntimeException('Chủ đề và trình độ này chưa có câu hỏi hợp lệ.', 404);
        }

        // Preload unit vocabularies ONCE to avoid N+1 SQL round-trips over cloud TLS (for speaking & explanations)
        $vStmt = $db->prepare('SELECT id, unit_id, cefr_level, word, meaning, pronunciation, example_sentence
            FROM vocabularies WHERE unit_id = ?');
        $vStmt->execute([$unitId]);
        $unitVocabsById = [];
        $unitVocabsByText = [];
        foreach ($vStmt->fetchAll() as $vRow) {
            $unitVocabsById[(string) $vRow['id']] = $vRow;
            $wKey = mb_strtolower(trim((string) ($vRow['word'] ?? '')));
            $mKey = mb_strtolower(trim((string) ($vRow['meaning'] ?? '')));
            if ($wKey !== '' && !isset($unitVocabsByText[$wKey])) {
                $unitVocabsByText[$wKey] = $vRow;
            }
            if ($mKey !== '' && !isset($unitVocabsByText[$mKey])) {
                $unitVocabsByText[$mKey] = $vRow;
            }
        }

        $seen = [];
        $correctCount = 0;
        $totalQuestions = 0;
        $streak = 0;
        $maxStreak = 0;
        $pointsEarned = 0;
        $mistakes = [];
        $gradedItems = [];

        foreach ($answers as $item) {
            if (!is_array($item)) throw new InvalidArgumentException('Định dạng câu trả lời không hợp lệ.');
            $qId = ContentRules::contentId($item['question_id'] ?? '');
            if (isset($seen[$qId])) continue; // ignore duplicate question IDs in one attempt

            // Handle canonical speaking challenges (`sw_<vocab_id>` / `ss_<vocab_id>`)
            $speakingMeta = SpeakingGradingService::parseSpeakingId($qId);
            if ($speakingMeta !== null) {
                $vRow = $unitVocabsById[$speakingMeta['vocab_id']] ?? null;
                $challenge = $vRow !== null
                    ? SpeakingGradingService::formatChallengeRow($vRow, $qId, $speakingMeta['is_sentence'])
                    : null;
                if (!$challenge
                    || (int) $challenge['unit_id'] !== $unitId
                    || strtoupper((string) $challenge['cefr_level']) !== $cefrLevel) {
                    throw new InvalidArgumentException("Câu phát âm {$qId} không thuộc chủ đề/trình độ đã chọn.");
                }
                $seen[$qId] = true;
                $isSkipped = !empty($item['skipped']);
                if ($isSkipped) {
                    // Quiet-room skip: does NOT penalize accuracy/streak/hearts,
                    // but saves to user_mistakes so the learner can practice pronunciation later.
                    $gradedItems[] = [
                        'question_id' => $qId,
                        'is_correct' => false,
                        'is_skipped_speaking' => true,
                    ];
                    continue;
                }

                $submitted = $item['answer'] ?? '';
                $spoken = is_scalar($submitted) ? trim((string) $submitted) : '';
                $eval = SpeakingGradingService::evaluatePronunciation($challenge['target_text'], $spoken);
                $isCorrect = $eval['passed'];
                $totalQuestions++;

                if ($isCorrect) {
                    $correctCount++;
                    $streak++;
                    if ($streak > $maxStreak) $maxStreak = $streak;
                    $multiplier = $streak >= 10 ? 10 : ($streak >= 5 ? 5 : ($streak >= 3 ? 3 : 1));
                    $pointsEarned += 10 * $multiplier;
                } else {
                    $streak = 0;
                    $mistakes[] = [
                        'question_id' => $qId,
                        'question_text' => ($challenge['is_sentence'] ? 'Đọc câu: ' : 'Đọc từ: ') . $challenge['target_text'],
                        'type' => 'speaking',
                        'user_answer' => $spoken !== '' ? $spoken : 'Chưa phát âm đạt',
                        'correct_answer' => $challenge['target_text'],
                        'explanation' => SpeakingGradingService::buildExplanation($challenge),
                    ];
                }
                $gradedItems[] = [
                    'question_id' => $qId,
                    'is_correct' => $isCorrect,
                    'is_skipped_speaking' => false,
                ];
                continue;
            }

            if (!isset($byId[$qId])) {
                throw new InvalidArgumentException("Câu hỏi {$qId} không thuộc chủ đề/trình độ đã chọn.");
            }
            $seen[$qId] = true;
            $q = $byId[$qId];
            $submitted = $item['answer'] ?? '';
            $isCorrect = self::evaluateAnswer($q, $submitted);
            $totalQuestions++;

            if ($isCorrect) {
                $correctCount++;
                $streak++;
                if ($streak > $maxStreak) $maxStreak = $streak;
                $multiplier = $streak >= 10 ? 10 : ($streak >= 5 ? 5 : ($streak >= 3 ? 3 : 1));
                $pointsEarned += 10 * $multiplier;
            } else {
                $streak = 0;
                $userDisplay = is_array($submitted) ? implode(' ', $submitted) : (string) $submitted;
                $mistakes[] = [
                    'question_id' => $qId,
                    'question_text' => $q['question_text'],
                    'type' => $q['type'],
                    'user_answer' => $userDisplay,
                    'correct_answer' => self::displayAnswer($q),
                    'explanation' => self::buildExplanation($db, $q, $unitVocabsByText),
                ];
            }
            $gradedItems[] = [
                'question_id' => $qId,
                'is_correct' => $isCorrect,
                'is_skipped_speaking' => false,
            ];
        }

        if ($totalQuestions === 0) {
            throw new InvalidArgumentException('Không có câu trả lời hợp lệ để chấm điểm.');
        }

        $accuracy = round($correctCount / $totalQuestions, 4);
        $passed = !$forfeit && $accuracy >= 0.7;
        if ($forfeit) {
            $pointsEarned = 0;
            $maxStreak = 0;
        }

        $skippedIds = [];
        $wrongIds = [];
        $correctIds = [];
        foreach ($gradedItems as $g) {
            if (!empty($g['is_skipped_speaking'])) {
                $skippedIds[] = $g['question_id'];
            } elseif (!$g['is_correct']) {
                $wrongIds[] = $g['question_id'];
            } else {
                $correctIds[] = $g['question_id'];
            }
        }

        $db->beginTransaction();
        try {
            $db->prepare('INSERT INTO quiz_logs
                (attempt_id, user_uid, unit_id, cefr_level, correct_count, total_questions, accuracy, passed, points_earned, max_streak)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)')
                ->execute([$attemptId, $uid, $unitId, $cefrLevel, $correctCount, $totalQuestions, $accuracy, $passed ? 1 : 0, $pointsEarned, $maxStreak]);

            // Batch-upsert quiet-room skipped speaking items (1 SQL round-trip; due at 00:00 next day)
            if (!empty($skippedIds)) {
                $placeholders = implode(', ', array_fill(0, count($skippedIds), '(?, ?, ?, ?, 1, 0, 2.50, 1, TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL 1 DAY)), NOW())'));
                $params = [];
                foreach ($skippedIds as $qid) {
                    $params[] = $uid;
                    $params[] = $qid;
                    $params[] = $unitId;
                    $params[] = $cefrLevel;
                }
                $db->prepare("INSERT INTO user_mistakes
                    (user_uid, question_id, unit_id, cefr_level, wrong_count, correct_streak, ease_factor, interval_days, next_review_at, last_wrong_at)
                    VALUES {$placeholders}
                    ON DUPLICATE KEY UPDATE
                        correct_streak = 0,
                        interval_days = 1,
                        next_review_at = TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL 1 DAY)),
                        last_wrong_at = NOW()")
                    ->execute($params);
            }

            // Batch-upsert failed items (1 SQL round-trip instead of N queries; due at 00:00 next day)
            if (!empty($wrongIds)) {
                $placeholders = implode(', ', array_fill(0, count($wrongIds), '(?, ?, ?, ?, 1, 0, 2.30, 1, TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL 1 DAY)), NOW())'));
                $params = [];
                foreach ($wrongIds as $qid) {
                    $params[] = $uid;
                    $params[] = $qid;
                    $params[] = $unitId;
                    $params[] = $cefrLevel;
                }
                $db->prepare("INSERT INTO user_mistakes
                    (user_uid, question_id, unit_id, cefr_level, wrong_count, correct_streak, ease_factor, interval_days, next_review_at, last_wrong_at)
                    VALUES {$placeholders}
                    ON DUPLICATE KEY UPDATE
                        wrong_count = wrong_count + 1,
                        correct_streak = 0,
                        ease_factor = GREATEST(1.30, ease_factor - 0.20),
                        interval_days = 1,
                        next_review_at = TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL 1 DAY)),
                        last_wrong_at = NOW()")
                    ->execute($params);
            }

            // Single IN(...) query for correct answers instead of N per-question SELECTs
            if (!empty($correctIds)) {
                $inPh = implode(', ', array_fill(0, count($correctIds), '?'));
                $mStmt = $db->prepare("SELECT id, question_id, correct_streak, ease_factor, interval_days,
                        (next_review_at IS NULL OR DATE(next_review_at) <= CURDATE()) AS is_due,
                        (DATE(updated_at) < CURDATE()) AS updated_before_today
                    FROM user_mistakes WHERE user_uid = ? AND question_id IN ({$inPh})");
                $mStmt->execute([$uid, ...$correctIds]);
                $matched = $mStmt->fetchAll();
                if (!empty($matched)) {
                    $updStmt = $db->prepare('UPDATE user_mistakes
                        SET correct_streak = ?, ease_factor = ?, interval_days = ?, next_review_at = TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL ? DAY)), updated_at = NOW()
                        WHERE id = ?');
                    foreach ($matched as $m) {
                        $curStreak = (int) $m['correct_streak'];
                        $isDue = (int) ($m['is_due'] ?? 0) === 1;
                        $updatedBeforeToday = (int) ($m['updated_before_today'] ?? 0) === 1;
                        // Enforce same calendar-day Anti-Cramming rule & 4-stage ladder (3-7-10-14+ days)
                        if (!$isDue && $curStreak > 0 && !$updatedBeforeToday) {
                            continue;
                        }
                        $nextStreak = $curStreak + 1;
                        $nextEase = min(2.80, (float) $m['ease_factor'] + 0.10);
                        $nextInterval = match (true) {
                            $nextStreak === 1 => 3,
                            $nextStreak === 2 => 7,
                            $nextStreak === 3 => 10,
                            default => min(60, max(14, (int) round(max(10, (int) $m['interval_days']) * $nextEase))),
                        };
                        $updStmt->execute([$nextStreak, $nextEase, $nextInterval, $nextInterval, $m['id']]);
                    }
                }
            }

            // Update daily learning_stats
            $db->prepare('INSERT INTO learning_stats (stat_date, new_users, quizzes_taken, total_points)
                VALUES (CURDATE(), 0, 1, ?)
                ON DUPLICATE KEY UPDATE quizzes_taken = quizzes_taken + 1, total_points = total_points + VALUES(total_points)')
                ->execute([$pointsEarned]);

            // Update synced app_users totals if profile row exists
            $db->prepare('UPDATE app_users
                SET points = points + ?, total_points = total_points + ?, last_active_at = NOW()
                WHERE uid = ?')
                ->execute([$pointsEarned, $pointsEarned, $uid]);

            $db->commit();
        } catch (Throwable $e) {
            if ($db->inTransaction()) $db->rollBack();
            throw $e;
        }

        return [
            'already_submitted' => false,
            'attempt_id' => $attemptId,
            'unit_id' => $unitId,
            'cefr_level' => $cefrLevel,
            'correct_count' => $correctCount,
            'total_questions' => $totalQuestions,
            'accuracy' => $accuracy,
            'passed' => $passed,
            'points_earned' => $pointsEarned,
            'max_streak' => $maxStreak,
            'mistakes' => $mistakes,
        ];
    }

    private static function normalizeSpacing(string $s): string {
        return trim((string) preg_replace('/\s+/u', ' ', $s));
    }
}
