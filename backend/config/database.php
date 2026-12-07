<?php
require_once __DIR__ . '/environment.php';

try {
    $db = connectDatabase();
} catch (Throwable $e) {
    error_log('HisuESL database: ' . $e->getMessage());
    if (PHP_SAPI === 'cli') throw $e;
    http_response_code(503);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(['error' => 'Không kết nối được MySQL. Kiểm tra DB_HOST, DB_PORT, DB_NAME, DB_USER và DB_PASS trong backend/.env.'], JSON_UNESCAPED_UNICODE);
    exit;
}
