<?php
require_once __DIR__ . '/../services/FirebaseAuthService.php';
require_once __DIR__ . '/../services/QuizGradingService.php';
require_once __DIR__ . '/../services/RateLimiter.php';

$action = $route[2] ?? '';

try {
    $user = FirebaseAuthService::requireUser($db);
    $body = jsonInput();

    if ($action === 'check') {
        RateLimiter::check($db, 'quiz_check:' . $user['uid'], 200, 600);
        $questionId = (string) ($body['question_id'] ?? '');
        $answer = $body['answer'] ?? '';
        $result = QuizGradingService::checkSingle($db, $questionId, $answer);
        jsonResponse($result, 200);
    } elseif ($action === 'submit') {
        RateLimiter::check($db, 'quiz_submit:' . $user['uid'], 60, 600);
        $attemptId = (string) ($body['attempt_id'] ?? '');
        $unitId = ContentRules::positiveId($body['unit_id'] ?? '');
        $cefrLevel = (string) ($body['cefr_level'] ?? '');
        $answers = is_array($body['answers'] ?? null) ? $body['answers'] : [];
        $forfeit = !empty($body['forfeit']);
        $result = QuizGradingService::submitQuiz($db, $user['uid'], $attemptId, $unitId, $cefrLevel, $answers, $forfeit);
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
