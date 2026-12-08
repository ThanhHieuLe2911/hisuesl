<?php
require_once __DIR__ . '/../services/ContentRules.php';
require_once __DIR__ . '/environment.php';

function applyApiHeaders(string $allowedMethods = 'GET, POST, OPTIONS'): void {
    $origins = trim(envValue('CORS_ALLOWED_ORIGINS', '*'));
    if ($origins === '*') {
        header('Access-Control-Allow-Origin: *');
    } else {
        $reqOrigin = trim((string) ($_SERVER['HTTP_ORIGIN'] ?? ''));
        $allowed = array_map('trim', explode(',', $origins));
        if ($reqOrigin !== '' && in_array($reqOrigin, $allowed, true)) {
            header('Access-Control-Allow-Origin: ' . $reqOrigin);
            header('Vary: Origin');
        }
    }
    header('Access-Control-Allow-Methods: ' . $allowedMethods);
    header('Access-Control-Allow-Headers: Content-Type, Authorization');
    header('X-Content-Type-Options: nosniff');
    header('X-Frame-Options: DENY');
    header('Referrer-Policy: same-origin');
}

function jsonResponse($data, int $status = 200): void {
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR);
}

function jsonInput(): array {
    $raw = file_get_contents('php://input');
    if ($raw === false || trim($raw) === '') return [];
    try {
        $data = json_decode($raw, true, 512, JSON_THROW_ON_ERROR);
    } catch (JsonException $e) {
        jsonResponse(['error' => 'Dữ liệu JSON không hợp lệ.'], 400);
        exit;
    }
    if (!is_array($data)) {
        jsonResponse(['error' => 'Body phải là JSON object.'], 400);
        exit;
    }
    return $data;
}

function queryUnitId(string $key = 'unit_id'): int {
    try { return ContentRules::positiveId($_GET[$key] ?? ''); }
    catch (InvalidArgumentException $e) {
        jsonResponse(['error' => "$key must be a positive integer"], 400);
        exit;
    }
}

// Omitted level supports legacy reads and favorites across levels.
function queryLevel(): ?string {
    if (!array_key_exists('level', $_GET)) return null;
    try { return ContentRules::cefrLevel($_GET['level']); }
    catch (InvalidArgumentException $e) {
        jsonResponse(['error' => 'level must be A1, A2, B1 or B2'], 400);
        exit;
    }
}
