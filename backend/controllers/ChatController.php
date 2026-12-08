<?php
require_once __DIR__ . '/../services/FirebaseAuthService.php';
require_once __DIR__ . '/../services/RateLimiter.php';
require_once __DIR__ . '/../services/GeminiProxyService.php';

try {
    $user = FirebaseAuthService::requireUser($db);
    // Max 40 chat messages per hour per user (overrideable for tests)
    $maxPerHour = (int) envValue('CHAT_RATE_LIMIT_PER_HOUR', '40');
    RateLimiter::check($db, 'chat:' . $user['uid'], max(1, $maxPerHour), 3600);

    $body = jsonInput();
    $message = (string) ($body['message'] ?? '');
    $history = is_array($body['history'] ?? null) ? $body['history'] : [];
    $systemPrompt = (string) ($body['system_prompt'] ?? '');
    $stream = !isset($body['stream']) || (bool) $body['stream'];

    // Automatically enrich system prompt with learner's recent mistakes from MySQL if available
    $mStmt = $db->prepare('SELECT q.question_text, q.correct_answer, m.wrong_count
        FROM user_mistakes m
        INNER JOIN questions q ON q.id = m.question_id
        WHERE m.user_uid = ?
        ORDER BY m.wrong_count DESC, m.last_wrong_at DESC
        LIMIT 5');
    $mStmt->execute([$user['uid']]);
    $mistakes = $mStmt->fetchAll();
    if (!empty($mistakes)) {
        $lines = [];
        foreach ($mistakes as $m) {
            $ans = (string) $m['correct_answer'];
            $decoded = json_decode($ans, true);
            if (is_array($decoded)) $ans = implode(' ', $decoded);
            $lines[] = "- \"{$m['question_text']}\" (đáp án: {$ans}, sai {$m['wrong_count']} lần)";
        }
        $systemPrompt .= "\n\nCác câu/từ học viên hay làm sai gần đây (ưu tiên giải thích và lồng ghép ôn tập khi phù hợp):\n" . implode("\n", $lines);
    }

    if ($stream) {
        GeminiProxyService::stream($message, $history, $systemPrompt);
    } else {
        $result = GeminiProxyService::generate($message, $history, $systemPrompt);
        jsonResponse($result, 200);
    }
} catch (InvalidArgumentException $e) {
    jsonResponse(['error' => $e->getMessage()], 400);
} catch (RuntimeException $e) {
    $code = $e->getCode();
    jsonResponse(['error' => $e->getMessage()], ($code >= 400 && $code < 600) ? $code : 500);
}
