<?php
require_once __DIR__ . '/../services/FirebaseAuthService.php';
require_once __DIR__ . '/../services/RateLimiter.php';
require_once __DIR__ . '/../services/SrsService.php';

$action = $route[2] ?? '';

try {
    $user = FirebaseAuthService::requireUser($db);

    if ($action === 'queue') {
        $limit = max(1, min(30, (int) ($_GET['limit'] ?? 10)));
        $includeUpcoming = isset($_GET['include_upcoming']) && $_GET['include_upcoming'] === '1';
        $excludeSpeaking = isset($_GET['exclude_speaking']) && $_GET['exclude_speaking'] === '1';
        $result = SrsService::queue($db, $user['uid'], $limit, $includeUpcoming, $excludeSpeaking);
        jsonResponse($result, 200);
    } elseif ($action === 'review') {
        RateLimiter::check($db, 'srs_review:' . $user['uid'], 180, 600);
        $body = jsonInput();
        $questionId = (string) ($body['question_id'] ?? '');
        $answer = $body['answer'] ?? '';
        $isRetry = !empty($body['is_retry']);
        $result = SrsService::submitReview($db, $user['uid'], $questionId, $answer, $isRetry);
        jsonResponse($result, 200);
    } elseif ($action === 'claim-heart') {
        $result = SrsService::claimDailyHeartRecovery($db, $user['uid']);
        jsonResponse($result, 200);
    } else {
        jsonResponse(['error' => 'Endpoint not found'], 404);
    }
} catch (InvalidArgumentException $e) {
    jsonResponse(['error' => $e->getMessage()], 400);
} catch (RuntimeException $e) {
    $code = $e->getCode();
    jsonResponse(['error' => $e->getMessage()], ($code >= 400 && $code < 600) ? $code : 400);
}
