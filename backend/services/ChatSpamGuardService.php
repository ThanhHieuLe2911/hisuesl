<?php

/**
 * Server-side Chat Anti-Spam Guard, Escalating Ban Ladder & Admin Notification Service.
 *
 * Rules enforced BEFORE calling Google Gemini API (0 API tokens burned on spam):
 * 1. Content pre-filters:
 *    - No alphabetic letters at all (e.g. "123456", "???!!!").
 *    - Any single character repeated > 4 consecutive times (5+ in a row, e.g. "aaaaa", "!!!!!")
 *      or a 2-3 char pattern mashed 5+ times in a row (e.g. "asdasdasdasdasd").
 *    - Gibberish / keyboard smash: non-URL/non-IPA word > 25 chars, >= 6 consecutive consonants
 *      without any English/Vietnamese vowel, >= 7-letter word with 0 vowels (ignoring short acronyms),
 *      keyboard-row smash ("qwertyuiop", "asdfghjkl", "zxcvbnm"), or >= 65% symbols on long inputs.
 *    - Exact duplicate message re-sent within 45 seconds (SHA-256 hash; exempts "tiếp tục"/"continue").
 * 2. Warning & Escalating Ban + Probation Window (using MySQL server clock exclusively):
 *    - Clean user (ban_stage = 0): strike 1 & 2 within 5 minutes -> Warning (HTTP 400);
 *      strike 3 -> Stage 1 ban (20 minutes).
 *    - Ban ladder (minutes): Stage 1 = 20m, Stage 2 = 1h (60m), Stage 3 = 2h (120m),
 *      Stage 4 = 4h (240m), Stage 5 = 8h (480m), Stage 6 = 24h (1440m, ceiling).
 *    - Probation window after unban equals the exact duration of the ban just served:
 *      probation_until = banned_until + stage_duration.
 *      Re-offending during probation immediately escalates to the next ban stage (no 2 warnings).
 *    - Surviving banned_until + probation_until cleanly with no spam automatically resets the user
 *      back to clean status (ban_stage = 0, warning_count = 0).
 * 3. Admin notifications:
 *    - Every official AI chat ban (Stage 1..6) inserts an unread notification into `admin_notifications`
 *      for the Web Admin notification bell (super_admin).
 */
final class ChatSpamGuardService {
    public const WARNING_WINDOW_SECONDS = 300;   // 5 minutes
    public const WARNINGS_BEFORE_BAN = 2;        // 1st & 2nd warn, 3rd bans
    public const DUPLICATE_WINDOW_SECONDS = 45;  // 45 seconds

    /** @var array<int, int> stage => ban duration in minutes */
    public const BAN_STAGES_MINUTES = [
        1 => 20,    // 20 phút
        2 => 60,    // 1 giờ
        3 => 120,   // 2 giờ
        4 => 240,   // 4 giờ
        5 => 480,   // 8 giờ
        6 => 1440,  // 24 giờ
    ];

    private const DUPLICATE_EXEMPT = ['tiếp tục', 'tiep tuc', 'continue'];

    private const KEYBOARD_ROWS = [
        'qwertyuiop',
        'poiuytrewq',
        'asdfghjkl',
        'lkjhgfdsa',
        'zxcvbnm',
        'mnbvcxz',
    ];

    private static array $bootstrappedDbs = [];

    /**
     * Ensures `chat_spam_states` and `admin_notifications` exist (safe idempotent DDL).
     */
    public static function ensureTables(PDO $db): void {
        $key = spl_object_id($db);
        if (isset(self::$bootstrappedDbs[$key])) {
            return;
        }
        $db->exec("CREATE TABLE IF NOT EXISTS chat_spam_states (
            user_uid             VARCHAR(128) NOT NULL PRIMARY KEY,
            warning_count        TINYINT NOT NULL DEFAULT 0,
            warning_window_start TIMESTAMP NULL,
            ban_stage            TINYINT NOT NULL DEFAULT 0,
            banned_until         TIMESTAMP NULL,
            probation_until      TIMESTAMP NULL,
            last_message_hash    CHAR(64) NULL,
            last_message_at      TIMESTAMP NULL,
            last_spam_reason     VARCHAR(255) NULL,
            last_spam_sample     VARCHAR(255) NULL,
            total_spam_events    INT NOT NULL DEFAULT 0,
            updated_at           TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            INDEX idx_chat_spam_banned (banned_until),
            INDEX idx_chat_spam_stage (ban_stage)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

        $db->exec("CREATE TABLE IF NOT EXISTS admin_notifications (
            id          BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
            type        VARCHAR(32) NOT NULL DEFAULT 'chat_spam',
            user_uid    VARCHAR(128) NOT NULL,
            title       VARCHAR(255) NOT NULL,
            message     TEXT NOT NULL,
            ban_stage   TINYINT NOT NULL DEFAULT 0,
            ban_minutes INT NOT NULL DEFAULT 0,
            is_read     TINYINT(1) NOT NULL DEFAULT 0,
            created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX idx_admin_notif_read_created (is_read, created_at),
            INDEX idx_admin_notif_user (user_uid, created_at)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

        self::$bootstrappedDbs[$key] = true;
    }

    public static function formatDurationVi(int $minutes): string {
        if ($minutes < 60) {
            return $minutes . ' phút';
        }
        $hours = intdiv($minutes, 60);
        $rem = $minutes % 60;
        return $rem === 0 ? ($hours . ' giờ') : ($hours . ' giờ ' . $rem . ' phút');
    }

    public static function formatRemainingVi(int $seconds): string {
        $seconds = max(1, $seconds);
        if ($seconds < 60) {
            return $seconds . ' giây';
        }
        $totalMinutes = (int) ceil($seconds / 60);
        if ($totalMinutes < 60) {
            return $totalMinutes . ' phút';
        }
        $hours = intdiv($totalMinutes, 60);
        $mins = $totalMinutes % 60;
        return $mins === 0 ? ($hours . ' giờ') : ($hours . ' giờ ' . $mins . ' phút');
    }

    public static function normalizeForHash(string $message): string {
        $trimmed = trim($message);
        $collapsed = preg_replace('/\s+/u', ' ', $trimmed) ?? $trimmed;
        return mb_strtolower($collapsed, 'UTF-8');
    }

    /**
     * Pure content spam detector (runs in < 1 ms, zero DB / API calls).
     * Returns ['is_spam' => bool, 'code' => ?string, 'reason' => ?string].
     */
    public static function detectContentSpam(string $rawMessage): array {
        $message = trim($rawMessage);
        if ($message === '') {
            return ['is_spam' => false, 'code' => null, 'reason' => null];
        }

        // 1. No alphabetic letter at all (e.g. "123456", "???!!!", "@@@")
        if (preg_match('/\p{L}/u', $message) !== 1) {
            return [
                'is_spam' => true,
                'code' => 'no_letters',
                'reason' => 'Tin nhắn không chứa nội dung chữ cái hợp lệ.',
            ];
        }

        // 2. Single character repeated > 4 consecutive times (5+ in a row: "aaaaa", "!!!!!", "11111")
        // Allows legitimate large numbers like "100000" or "5000000" while blocking "11111" / "00000".
        if (preg_match('/([^\d])\1{4,}/u', $message) === 1
            || preg_match('/(?<!\d)(\d)\1{4,}/u', $message) === 1) {
            return [
                'is_spam' => true,
                'code' => 'repeated_chars',
                'reason' => 'Tin nhắn chứa ký tự lặp liên tiếp quá 4 lần.',
            ];
        }

        // 2b. Short 2-3 char sequence mashed 5+ consecutive times (e.g. "ababababab", "asdasdasdasdasd")
        if (preg_match('/(.{2,3})\1{4,}/iu', $message) === 1) {
            return [
                'is_spam' => true,
                'code' => 'repeated_pattern',
                'reason' => 'Tin nhắn chứa chuỗi ký tự lặp lại vô nghĩa.',
            ];
        }

        // 3. Symbol/noise ratio on messages >= 12 chars (prevents hiding 1 letter in symbols like "a!@#$%^&*()_+")
        $noSpace = preg_replace('/\s+/u', '', $message) ?? $message;
        $totalNonSpace = mb_strlen($noSpace, 'UTF-8');
        if ($totalNonSpace >= 12) {
            preg_match_all('/\p{L}/u', $noSpace, $letterMatches);
            $letterCount = count($letterMatches[0]);
            $nonLetterRatio = ($totalNonSpace - $letterCount) / $totalNonSpace;
            if ($nonLetterRatio >= 0.65) {
                return [
                    'is_spam' => true,
                    'code' => 'symbol_noise',
                    'reason' => 'Tin nhắn chứa quá nhiều ký tự nhiễu không phải văn bản học tập.',
                ];
            }
        }

        // 4. Token-level gibberish & keyboard-mash checks
        $tokens = preg_split('/\s+/u', $message) ?: [];
        foreach ($tokens as $rawToken) {
            $tok = trim($rawToken);
            if ($tok === '') continue;
            // Skip URLs and IPA phonetic brackets
            if (preg_match('#^(https?://|www\.)#i', $tok) === 1) continue;
            if (str_starts_with($tok, '/') && str_ends_with($tok, '/')) continue;

            // Split hyphenated compounds (e.g. "mother-in-law") into sub-tokens
            $subTokens = preg_split('/[-–—\/]+/u', $tok) ?: [$tok];
            foreach ($subTokens as $sub) {
                $clean = preg_replace('/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/u', '', $sub) ?? '';
                if ($clean === '') continue;

                $len = mb_strlen($clean, 'UTF-8');
                // 4a. Abnormally long unbroken token (> 25 chars)
                if ($len > 25) {
                    return [
                        'is_spam' => true,
                        'code' => 'long_gibberish',
                        'reason' => 'Tin nhắn chứa chuỗi ký tự liền nhau dài bất thường.',
                    ];
                }

                // Pure letters check for consonant runs / vowel-less gibberish / keyboard rows
                $lettersOnly = preg_replace('/[^\p{L}]/u', '', $clean) ?? '';
                $letterLen = mb_strlen($lettersOnly, 'UTF-8');
                if ($letterLen === 0) continue;

                // Skip short ALL-CAPS acronyms (<= 6 chars: IELTS, TOEIC, VSTEP, CEFR, HTTPS, MYSQL, PHP...)
                $isShortAcronym = ($letterLen <= 6 && $lettersOnly === mb_strtoupper($lettersOnly, 'UTF-8'));
                if ($isShortAcronym) continue;

                $lower = mb_strtolower($lettersOnly, 'UTF-8');

                // 4b. Keyboard row mash (e.g. "qwertyuiop", "asdfgh", "zxcvbn")
                if ($letterLen >= 6) {
                    foreach (self::KEYBOARD_ROWS as $row) {
                        $rowLen = strlen($row);
                        for ($pos = 0; $pos <= $rowLen - 6; $pos++) {
                            $needle = substr($row, $pos, 6);
                            if (str_contains($lower, $needle)) {
                                return [
                                    'is_spam' => true,
                                    'code' => 'keyboard_smash',
                                    'reason' => 'Tin nhắn chứa chuỗi gõ phím ngẫu nhiên vô nghĩa.',
                                ];
                            }
                        }
                    }
                }

                // Replace English & Vietnamese vowels (including y/đ-safe vowel check) with spaces to measure consonant runs
                $consonantOnly = preg_replace(
                    '/[aeiouyàáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵ]/u',
                    ' ',
                    $lower
                ) ?? $lower;

                // 4c. 7+ letter word with zero vowels at all (e.g. "bcdfghj", "klmnpqr")
                if ($letterLen >= 7 && trim($consonantOnly) === $lower) {
                    return [
                        'is_spam' => true,
                        'code' => 'no_vowels',
                        'reason' => 'Tin nhắn chứa chuỗi ký tự vô nghĩa không có nguyên âm.',
                    ];
                }

                // 4d. >= 6 consecutive consonants inside any token (e.g. "asdfghjkl" -> "sdfghjkl" = 8)
                $runs = preg_split('/\s+/u', trim($consonantOnly)) ?: [];
                foreach ($runs as $run) {
                    if (mb_strlen($run, 'UTF-8') >= 6) {
                        return [
                            'is_spam' => true,
                            'code' => 'consonant_mash',
                            'reason' => 'Tin nhắn chứa chuỗi phụ âm liên tiếp vô nghĩa.',
                        ];
                    }
                }
            }
        }

        return ['is_spam' => false, 'code' => null, 'reason' => null];
    }

    /**
     * Reads current spam/ban/probation status for a learner (auto-resets expired probation cleanly).
     */
    public static function status(PDO $db, string $uid): array {
        self::ensureTables($db);
        $row = self::fetchStateWithClock($db, $uid, false);
        if (!$row) {
            return self::cleanStatus();
        }

        // If user survived ban + probation without re-offending -> auto-reset to clean state!
        $banStage = (int) $row['ban_stage'];
        $banRem = (int) ($row['ban_remaining_sec'] ?? 0);
        $probRem = (int) ($row['probation_remaining_sec'] ?? 0);
        if ($banStage > 0 && $banRem <= 0 && $probRem <= 0) {
            self::resetToClean($db, $uid);
            return self::cleanStatus();
        }

        return self::formatStatusRow($row);
    }

    /**
     * Inspects an incoming chat message before Gemini is called.
     * - Returns ['allowed' => true, 'status' => ..., 'message_hash' => ...] if clean.
     * - Returns ['allowed' => false, 'http_code' => 400|429, 'spam_action' => 'warning'|'banned',
     *            'error' => ..., 'spam_code' => ..., 'retry_after' => int, 'status' => ...] if blocked.
     */
    public static function inspectAndEnforce(PDO $db, array $user, string $message): array {
        self::ensureTables($db);
        $uid = (string) ($user['uid'] ?? '');
        $msgNorm = self::normalizeForHash($message);
        $msgHash = hash('sha256', $msgNorm);

        $ownTx = !$db->inTransaction();
        if ($ownTx) {
            $db->beginTransaction();
        }

        try {
            // Ensure state row exists and lock it FOR UPDATE against parallel spam bursts
            $db->prepare('INSERT IGNORE INTO chat_spam_states (user_uid) VALUES (?)')->execute([$uid]);
            $row = self::fetchStateWithClock($db, $uid, true);

            $banStage = (int) ($row['ban_stage'] ?? 0);
            $banRem = (int) ($row['ban_remaining_sec'] ?? 0);
            $probRem = (int) ($row['probation_remaining_sec'] ?? 0);
            $warnCount = (int) ($row['warning_count'] ?? 0);
            $warnElapsed = $row['warning_elapsed_sec'] !== null ? (int) $row['warning_elapsed_sec'] : null;

            // Case 1: Currently under active AI chat ban -> reject immediately without extending ban
            if ($banStage > 0 && $banRem > 0) {
                $status = self::formatStatusRow($row);
                if ($ownTx) $db->commit();
                $remText = self::formatRemainingVi($banRem);
                return [
                    'allowed' => false,
                    'http_code' => 429,
                    'spam_action' => 'banned',
                    'spam_code' => 'active_ban',
                    'retry_after' => $banRem,
                    'error' => "Tính năng trò chuyện AI của bạn đang bị tạm khóa do vi phạm spam. Vui lòng thử lại sau {$remText}.",
                    'status' => $status,
                ];
            }

            // Case 2: Past ban + probation window cleanly -> auto-reset back to completely clean user!
            if ($banStage > 0 && $banRem <= 0 && $probRem <= 0) {
                self::resetToClean($db, $uid);
                $banStage = 0;
                $warnCount = 0;
                $warnElapsed = null;
                $row['ban_stage'] = 0;
                $row['warning_count'] = 0;
                $row['banned_until'] = null;
                $row['probation_until'] = null;
                $row['ban_remaining_sec'] = 0;
                $row['probation_remaining_sec'] = 0;
            }

            // Reset expired 5-minute warning window when clean
            if ($banStage === 0 && $warnCount > 0 && ($warnElapsed === null || $warnElapsed > self::WARNING_WINDOW_SECONDS)) {
                $warnCount = 0;
            }

            // Detect content spam first
            $detection = self::detectContentSpam($message);

            // Detect exact duplicate spam within 45s (if not already flagged and not exempt continuation)
            if (!$detection['is_spam'] && !in_array($msgNorm, self::DUPLICATE_EXEMPT, true)) {
                $lastHash = (string) ($row['last_message_hash'] ?? '');
                $lastMsgElapsed = $row['last_message_elapsed_sec'] !== null ? (int) $row['last_message_elapsed_sec'] : null;
                if ($lastHash !== '' && hash_equals($lastHash, $msgHash)
                    && $lastMsgElapsed !== null && $lastMsgElapsed >= 0
                    && $lastMsgElapsed <= self::DUPLICATE_WINDOW_SECONDS) {
                    $detection = [
                        'is_spam' => true,
                        'code' => 'duplicate_message',
                        'reason' => 'Bạn vừa gửi lặp lại nguyên văn cùng một tin nhắn trong thời gian ngắn.',
                    ];
                }
            }

            if (!$detection['is_spam']) {
                // Clean message! Record hash/timestamp for future duplicate detection and allow.
                $db->prepare('UPDATE chat_spam_states
                    SET last_message_hash = ?, last_message_at = NOW(), warning_count = ?
                    WHERE user_uid = ?')
                    ->execute([$msgHash, $warnCount, $uid]);
                $fresh = self::fetchStateWithClock($db, $uid, false);
                if ($ownTx) $db->commit();
                return [
                    'allowed' => true,
                    'message_hash' => $msgHash,
                    'status' => $fresh ? self::formatStatusRow($fresh) : self::cleanStatus(),
                ];
            }

            // SPAM DETECTED!
            $reason = (string) $detection['reason'];
            $sample = mb_substr(preg_replace('/\s+/u', ' ', trim($message)) ?? '', 0, 140, 'UTF-8');
            $inProbation = ($banStage > 0 && $banRem <= 0 && $probRem > 0);

            if (!$inProbation) {
                // Clean user: strike 1 & 2 -> warning; strike 3 -> Stage 1 ban (20 min)
                $nextWarn = $warnCount + 1;
                if ($nextWarn <= self::WARNINGS_BEFORE_BAN) {
                    $db->prepare('UPDATE chat_spam_states
                        SET warning_count = ?,
                            warning_window_start = CASE WHEN ? = 1 THEN NOW() ELSE COALESCE(warning_window_start, NOW()) END,
                            last_spam_reason = ?,
                            last_spam_sample = ?,
                            total_spam_events = total_spam_events + 1
                        WHERE user_uid = ?')
                        ->execute([$nextWarn, $nextWarn, $reason, $sample, $uid]);

                    $fresh = self::fetchStateWithClock($db, $uid, false);
                    if ($ownTx) $db->commit();

                    $remainingWarnings = self::WARNINGS_BEFORE_BAN - $nextWarn;
                    $warnMsg = $remainingWarnings > 0
                        ? "Cảnh báo spam (lần {$nextWarn}/" . self::WARNINGS_BEFORE_BAN . "): {$reason} Nếu tiếp tục tái diễn, tính năng trò chuyện AI sẽ bị tạm khóa 20 phút."
                        : "Cảnh báo cuối cùng (lần {$nextWarn}/" . self::WARNINGS_BEFORE_BAN . "): {$reason} Tái phạm thêm 1 lần nữa sẽ bị tạm khóa trò chuyện AI 20 phút!";

                    return [
                        'allowed' => false,
                        'http_code' => 400,
                        'spam_action' => 'warning',
                        'spam_code' => (string) $detection['code'],
                        'retry_after' => 0,
                        'error' => $warnMsg,
                        'status' => $fresh ? self::formatStatusRow($fresh) : self::cleanStatus(),
                    ];
                }

                // Strike 3 -> Stage 1 ban (20 minutes)
                $nextStage = 1;
            } else {
                // Re-offended inside probation window -> immediately escalate to next stage (cap at Stage 6 = 24h)
                $nextStage = min(6, $banStage + 1);
            }

            $banMinutes = self::BAN_STAGES_MINUTES[$nextStage];
            $probationTotalMinutes = $banMinutes * 2; // banned_until = +banMinutes, probation_until = banned_until + banMinutes

            $db->prepare('UPDATE chat_spam_states
                SET warning_count = 0,
                    warning_window_start = NULL,
                    ban_stage = ?,
                    banned_until = DATE_ADD(NOW(), INTERVAL ? MINUTE),
                    probation_until = DATE_ADD(NOW(), INTERVAL ? MINUTE),
                    last_spam_reason = ?,
                    last_spam_sample = ?,
                    total_spam_events = total_spam_events + 1
                WHERE user_uid = ?')
                ->execute([$nextStage, $banMinutes, $probationTotalMinutes, $reason, $sample, $uid]);

            // Create Admin Notification for super_admin bell!
            self::createAdminNotification($db, $user, $nextStage, $banMinutes, $reason, $sample, $inProbation);

            $fresh = self::fetchStateWithClock($db, $uid, false);
            if ($ownTx) $db->commit();

            $durText = self::formatDurationVi($banMinutes);
            $nextHint = $nextStage < 6
                ? ' Nếu tiếp tục tái phạm trong ' . $durText . ' sau khi hết khóa, mức phạt sẽ tăng lên ' . self::formatDurationVi(self::BAN_STAGES_MINUTES[$nextStage + 1]) . '.'
                : ' Nếu tiếp tục tái phạm trong 24 giờ sau khi hết khóa, tài khoản sẽ tiếp tục bị khóa 24 giờ và báo cho Quản trị viên.';

            return [
                'allowed' => false,
                'http_code' => 429,
                'spam_action' => 'banned',
                'spam_code' => (string) $detection['code'],
                'retry_after' => $banMinutes * 60,
                'error' => "Bạn đã bị tạm khóa trò chuyện AI trong {$durText} do spam ({$reason}).{$nextHint}",
                'status' => $fresh ? self::formatStatusRow($fresh) : self::cleanStatus(),
            ];
        } catch (Throwable $e) {
            if ($ownTx && $db->inTransaction()) {
                $db->rollBack();
            }
            throw $e;
        }
    }

    /**
     * Clears `last_message_hash` if Gemini failed transiently so learner can safely retry their real message.
     */
    public static function clearLastMessageHash(PDO $db, string $uid): void {
        self::ensureTables($db);
        $db->prepare('UPDATE chat_spam_states SET last_message_hash = NULL, last_message_at = NULL WHERE user_uid = ?')
            ->execute([$uid]);
    }

    /**
     * Admin manual action: lift active AI chat ban and reset user back to clean state.
     */
    public static function unbanUser(PDO $db, string $uid): void {
        self::ensureTables($db);
        self::resetToClean($db, $uid);
    }

    // ---- Admin notification helpers ----

    public static function unreadNotificationCount(PDO $db): int {
        self::ensureTables($db);
        return (int) $db->query('SELECT COUNT(*) FROM admin_notifications WHERE is_read = 0')->fetchColumn();
    }

    public static function recentNotifications(PDO $db, int $limit = 12): array {
        self::ensureTables($db);
        $limit = max(1, min(100, $limit));
        $stmt = $db->prepare("SELECT n.*, u.display_name, u.email
            FROM admin_notifications n
            LEFT JOIN app_users u ON u.uid = n.user_uid
            ORDER BY n.is_read ASC, n.created_at DESC, n.id DESC
            LIMIT {$limit}");
        $stmt->execute();
        return $stmt->fetchAll(PDO::FETCH_ASSOC);
    }

    public static function markNotificationRead(PDO $db, int $id): void {
        self::ensureTables($db);
        $db->prepare('UPDATE admin_notifications SET is_read = 1 WHERE id = ?')->execute([$id]);
    }

    public static function markAllNotificationsRead(PDO $db): void {
        self::ensureTables($db);
        $db->exec('UPDATE admin_notifications SET is_read = 1 WHERE is_read = 0');
    }

    // ---- Private helpers ----

    private static function createAdminNotification(
        PDO $db,
        array $user,
        int $stage,
        int $banMinutes,
        string $reason,
        string $sample,
        bool $wasProbationEscalation
    ): void {
        $uid = (string) ($user['uid'] ?? '');
        $name = trim((string) ($user['name'] ?? ''));
        $email = trim((string) ($user['email'] ?? ''));
        $who = $name !== '' ? $name : ($email !== '' ? $email : $uid);
        $durText = self::formatDurationVi($banMinutes);

        $title = $wasProbationEscalation
            ? "Tái phạm spam AI (Bậc {$stage} – Khóa {$durText}): {$who}"
            : "Phát hiện spam AI (Bậc {$stage} – Khóa {$durText}): {$who}";

        $msg = "Học viên {$who}" . ($email !== '' ? " ({$email})" : '')
            . " vừa bị tạm khóa trò chuyện Hisubot {$durText}. Lý do: {$reason}"
            . ($sample !== '' ? " | Mẫu tin: \"{$sample}\"" : '');

        $db->prepare('INSERT INTO admin_notifications (type, user_uid, title, message, ban_stage, ban_minutes, is_read)
            VALUES (?, ?, ?, ?, ?, ?, 0)')
            ->execute(['chat_spam', $uid, mb_substr($title, 0, 255, 'UTF-8'), $msg, $stage, $banMinutes]);
    }

    private static function resetToClean(PDO $db, string $uid): void {
        $db->prepare('UPDATE chat_spam_states
            SET warning_count = 0,
                warning_window_start = NULL,
                ban_stage = 0,
                banned_until = NULL,
                probation_until = NULL
            WHERE user_uid = ?')->execute([$uid]);
    }

    private static function fetchStateWithClock(PDO $db, string $uid, bool $forUpdate): ?array {
        $lock = $forUpdate ? ' FOR UPDATE' : '';
        $stmt = $db->prepare("SELECT user_uid, warning_count, warning_window_start,
                ban_stage, banned_until, probation_until,
                last_message_hash, last_message_at, last_spam_reason, last_spam_sample, total_spam_events,
                TIMESTAMPDIFF(SECOND, NOW(), banned_until) AS ban_remaining_sec,
                TIMESTAMPDIFF(SECOND, NOW(), probation_until) AS probation_remaining_sec,
                TIMESTAMPDIFF(SECOND, warning_window_start, NOW()) AS warning_elapsed_sec,
                TIMESTAMPDIFF(SECOND, last_message_at, NOW()) AS last_message_elapsed_sec
            FROM chat_spam_states
            WHERE user_uid = ?{$lock}");
        $stmt->execute([$uid]);
        $row = $stmt->fetch(PDO::FETCH_ASSOC);
        return $row ?: null;
    }

    private static function cleanStatus(): array {
        return [
            'is_banned' => false,
            'ban_stage' => 0,
            'ban_minutes' => 0,
            'banned_until' => null,
            'remaining_seconds' => 0,
            'in_probation' => false,
            'probation_until' => null,
            'probation_remaining_seconds' => 0,
            'warning_count' => 0,
            'warnings_before_ban' => self::WARNINGS_BEFORE_BAN,
            'total_spam_events' => 0,
            'last_spam_reason' => null,
            'last_spam_sample' => null,
        ];
    }

    private static function formatStatusRow(array $row): array {
        $stage = (int) ($row['ban_stage'] ?? 0);
        $banRem = max(0, (int) ($row['ban_remaining_sec'] ?? 0));
        $probRem = max(0, (int) ($row['probation_remaining_sec'] ?? 0));
        $isBanned = $stage > 0 && $banRem > 0;
        $inProbation = $stage > 0 && !$isBanned && $probRem > 0;
        $warnCount = (int) ($row['warning_count'] ?? 0);
        $warnElapsed = $row['warning_elapsed_sec'] !== null ? (int) $row['warning_elapsed_sec'] : null;
        if ($stage === 0 && $warnCount > 0 && ($warnElapsed === null || $warnElapsed > self::WARNING_WINDOW_SECONDS)) {
            $warnCount = 0;
        }
        $banMinutes = $stage > 0 ? (self::BAN_STAGES_MINUTES[$stage] ?? 1440) : 0;

        return [
            'is_banned' => $isBanned,
            'ban_stage' => $stage,
            'ban_minutes' => $banMinutes,
            'banned_until' => $isBanned ? (string) $row['banned_until'] : null,
            'remaining_seconds' => $banRem,
            'in_probation' => $inProbation,
            'probation_until' => ($isBanned || $inProbation) ? (string) $row['probation_until'] : null,
            'probation_remaining_seconds' => $inProbation ? $probRem : 0,
            'warning_count' => $warnCount,
            'warnings_before_ban' => self::WARNINGS_BEFORE_BAN,
            'total_spam_events' => (int) ($row['total_spam_events'] ?? 0),
            'last_spam_reason' => $row['last_spam_reason'] !== null ? (string) $row['last_spam_reason'] : null,
            'last_spam_sample' => $row['last_spam_sample'] !== null ? (string) $row['last_spam_sample'] : null,
        ];
    }
}
