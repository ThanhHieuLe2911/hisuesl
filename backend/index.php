<?php
require_once __DIR__ . '/config/api.php';
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');
$path = rtrim(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?? '', '/');
if (!preg_match('~/api/(topics|vocabularies|questions|health)$~', $path, $route)) {
    jsonResponse(['error' => 'Endpoint not found'], 404); exit;
}
if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') { http_response_code(204); exit; }
if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    header('Allow: GET, OPTIONS'); jsonResponse(['error' => 'Method not allowed'], 405); exit;
}
require_once __DIR__ . '/config/database.php';
try {
    if ($route[1] === 'health') {
        $db->query('SELECT 1')->fetchColumn();
        jsonResponse(['status' => 'ok', 'database' => 'connected']);
    } else {
        $controllers = ['topics' => 'Topic', 'vocabularies' => 'Vocabulary', 'questions' => 'Question'];
        require __DIR__ . '/controllers/' . $controllers[$route[1]] . 'Controller.php';
    }
} catch (Throwable $e) {
    error_log('HisuESL API: ' . $e->getMessage());
    jsonResponse(['error' => 'Không đọc được học liệu. Kiểm tra dữ liệu và cấu hình backend.'], 500);
}
