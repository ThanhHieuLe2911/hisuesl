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
        $result = SrsService::queue($db, $user['uid'], $limit, $includeUpcoming);
        jsonResponse($result, 200);
    } elseif ($action === 'review') {
        RateLimiter::check($db, 'srs_review:' . $user['uid'], 180, 600);
        $body = jsonInput();
        $questionId = (string) ($body['question_id'] ?? '');
        $answer = $body['answer'] ?? '';
        $result = SrsService::submitReview($db, $user['uid'], $questionId, $answer);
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
