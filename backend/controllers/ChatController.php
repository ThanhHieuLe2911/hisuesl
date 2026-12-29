<?php
require_once __DIR__ . '/../services/FirebaseAuthService.php';
require_once __DIR__ . '/../services/RateLimiter.php';
require_once __DIR__ . '/../services/ChatSpamGuardService.php';
require_once __DIR__ . '/../services/HisubotPromptService.php';
require_once __DIR__ . '/../services/GeminiProxyService.php';

try {
    $user = FirebaseAuthService::requireUser($db);
    $uid = (string) $user['uid'];

    // 3-tier configurable rate limits tailored for Google Gemini Free Tier fairness
    $maxPerMin  = max(1, (int) envValue('CHAT_RATE_LIMIT_PER_MINUTE', '5'));
    $maxPerHour = max(1, (int) envValue('CHAT_RATE_LIMIT_PER_HOUR', '25'));
    $maxPerDay  = max(1, (int) envValue('CHAT_RATE_LIMIT_PER_DAY', '60'));

    $bucketMin  = 'chat:min:' . $uid;
    $bucketHour = 'chat:hour:' . $uid;
    $bucketDay  = 'chat:day:' . $uid;

    $readQuota = static function () use ($db, $uid, $bucketMin, $bucketHour, $bucketDay, $maxPerMin, $maxPerHour, $maxPerDay): array {
        $minStat  = RateLimiter::status($db, $bucketMin, $maxPerMin, 60);
        $hourStat = RateLimiter::status($db, $bucketHour, $maxPerHour, 3600);
        $dayStat  = RateLimiter::status($db, $bucketDay, $maxPerDay, 86400);
        return [
            'per_minute' => $minStat,
            'per_hour'   => $hourStat,
            'per_day'    => $dayStat,
            'remaining_today' => $dayStat['remaining'],
            'daily_limit'     => $dayStat['limit'],
            'spam_guard'      => ChatSpamGuardService::status($db, $uid),
            'limits' => [
                'free_max_chars'     => HisubotPromptService::modeLimits('free')['max_message_chars'],
                'roleplay_max_chars' => HisubotPromptService::modeLimits('roleplay')['max_message_chars'],
                'writing_max_chars'  => HisubotPromptService::modeLimits('writing')['max_message_chars'],
            ],
        ];
    };

    // GET /api/chat/quota — lightweight non-mutating quota & limits check
    if (($sub ?? '') === 'quota') {
        jsonResponse($readQuota(), 200);
        return;
    }

    $body = jsonInput();
    $message = trim((string) ($body['message'] ?? ''));
    $history = is_array($body['history'] ?? null) ? $body['history'] : [];
    $rawMode = isset($body['mode']) ? (string) $body['mode'] : 'free';
    $mode = HisubotPromptService::normalizeMode($rawMode);
    $topicId = HisubotPromptService::resolveTopicId($rawMode, $body['topic_id'] ?? null);
    $learnedUnits = is_array($body['learned_units'] ?? null) ? $body['learned_units'] : [];
    $fallbackCefr = isset($body['cefr_level']) ? (string) $body['cefr_level'] : null;
    $stream = !isset($body['stream']) || (bool) $body['stream'];

    // Build server-authoritative System Prompt & per-mode limits (ignores untrusted client system_prompt)
    $promptPack = HisubotPromptService::build($db, $user, $mode, $topicId, $learnedUnits, $fallbackCefr);
    $limits = $promptPack['limits'];

    // Validate message BEFORE consuming rate-limit quota
    if ($message === '') {
        throw new InvalidArgumentException('Vui lòng nhập nội dung tin nhắn.');
    }
    if (mb_strlen($message) > $limits['max_message_chars']) {
        throw new InvalidArgumentException("Tin nhắn tối đa {$limits['max_message_chars']} ký tự ở chế độ này.");
    }

    // Content anti-spam pre-filter + escalating ban ladder (0 Gemini tokens burned on spam!)
    $spamCheck = ChatSpamGuardService::inspectAndEnforce($db, $user, $message);
    if (!$spamCheck['allowed']) {
        if (!empty($spamCheck['retry_after'])) {
            header('Retry-After: ' . (int) $spamCheck['retry_after']);
        }
        jsonResponse([
            'error'       => $spamCheck['error'],
            'spam_action' => $spamCheck['spam_action'],
            'spam_code'   => $spamCheck['spam_code'],
            'spam_guard'  => $spamCheck['status'],
            'quota'       => $readQuota(),
        ], (int) $spamCheck['http_code']);
        return;
    }

    // Pre-check all 3 buckets before mutating so a rejected request never burns another bucket
    $pre = $readQuota();
    if ($pre['per_day']['remaining'] <= 0) {
        $waitMin = max(1, (int) ceil($pre['per_day']['retry_after'] / 60));
        header('Retry-After: ' . $pre['per_day']['retry_after']);
        throw new RuntimeException("Bạn đã dùng hết {$maxPerDay} lượt hỏi Hisubot hôm nay. Vui lòng quay lại sau khoảng {$waitMin} phút nhé!", 429);
    }
    if ($pre['per_hour']['remaining'] <= 0) {
        $waitMin = max(1, (int) ceil($pre['per_hour']['retry_after'] / 60));
        header('Retry-After: ' . $pre['per_hour']['retry_after']);
        throw new RuntimeException("Bạn đã đạt giới hạn {$maxPerHour} lượt/giờ. Nghỉ giải lao khoảng {$waitMin} phút rồi tiếp tục nhé!", 429);
    }
    if ($pre['per_minute']['remaining'] <= 0) {
        $waitSec = max(1, (int) $pre['per_minute']['retry_after']);
        header('Retry-After: ' . $waitSec);
        throw new RuntimeException("Bạn gửi hơi nhanh rồi! Chờ {$waitSec} giây rồi gửi tiếp nhé.", 429);
    }

    // Atomically record hits across all 3 buckets
    RateLimiter::check($db, $bucketMin, $maxPerMin, 60, 'Bạn gửi hơi nhanh rồi! Chờ {retry} giây rồi gửi tiếp nhé.');
    RateLimiter::check($db, $bucketHour, $maxPerHour, 3600, "Bạn đã đạt giới hạn {$maxPerHour} lượt/giờ. Vui lòng thử lại sau {retry} giây.");
    RateLimiter::check($db, $bucketDay, $maxPerDay, 86400, "Bạn đã dùng hết {$maxPerDay} lượt hỏi hôm nay. Vui lòng quay lại sau nhé!");

    $postQuota = $readQuota();
    $options = [
        'max_message_chars' => $limits['max_message_chars'],
        'max_output_tokens' => $limits['max_output_tokens'],
        'max_history_turns' => $limits['max_history_turns'],
        'max_turn_chars'    => $limits['max_turn_chars'],
        'done_meta' => [
            'mode'        => $promptPack['mode'],
            'cefr_level'  => $promptPack['cefr_level'],
            'topic_id'    => $promptPack['topic_id'],
            'topic_title' => $promptPack['topic_title'],
            'quota'       => $postQuota,
        ],
    ];

    if ($stream) {
        GeminiProxyService::stream($message, $history, $promptPack['system_prompt'], $options);
    } else {
        try {
            $result = GeminiProxyService::generate($message, $history, $promptPack['system_prompt'], $options);
            jsonResponse($result, 200);
        } catch (RuntimeException $geminiErr) {
            if ($geminiErr->getCode() >= 500) {
                ChatSpamGuardService::clearLastMessageHash($db, $uid);
            }
            throw $geminiErr;
        }
    }
} catch (InvalidArgumentException $e) {
    jsonResponse(['error' => $e->getMessage()], 400);
} catch (RuntimeException $e) {
    $code = $e->getCode();
    jsonResponse(['error' => $e->getMessage()], ($code >= 400 && $code < 600) ? $code : 500);
}
