<?php
require_once __DIR__ . '/../services/ContentRules.php';

function jsonResponse($data, int $status = 200): void {
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR);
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
