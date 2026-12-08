<?php
require_once __DIR__ . '/../services/OtpService.php';

$action = $route[2] ?? '';
$body = jsonInput();
$service = new OtpService($db);

try {
    if ($action === 'send') {
        $result = $service->send((string) ($body['email'] ?? ''));
        jsonResponse($result, 200);
    } elseif ($action === 'verify') {
        $result = $service->verify((string) ($body['email'] ?? ''), (string) ($body['otp'] ?? ''));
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
