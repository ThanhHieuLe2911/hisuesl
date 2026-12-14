<?php
$path = rtrim(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?? '', '/');
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

// Visiting the root domain (e.g. https://hisuesl.io.vn or /hisuesl_backend) redirects cleanly to Admin Panel
$scriptDir = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '')), '/');
if (($method === 'GET' || $method === 'HEAD') && ($path === '' || $path === $scriptDir)) {
    $adminTarget = ($scriptDir !== '' && $scriptDir !== '.' ? $scriptDir : '') . '/admin/';
    header('Location: ' . $adminTarget, true, 302);
    exit;
}

require_once __DIR__ . '/config/api.php';
applyApiHeaders('GET, POST, OPTIONS');

if ($method === 'OPTIONS') {
    http_response_code(204);
    exit;
}

if (!preg_match('~/api/([a-z0-9_-]+)(?:/([a-z0-9_-]+))?$~i', $path, $route)) {
    jsonResponse(['error' => 'Endpoint not found'], 404);
    exit;
}

$resource = strtolower($route[1]);
$sub = strtolower($route[2] ?? '');

// Exact route table: [resource, sub] => [allowed_methods, controller_key]
$routes = [
    'health:'         => [['GET'],  'health'],
    'topics:'         => [['GET'],  'Topic'],
    'vocabularies:'   => [['GET'],  'Vocabulary'],
    'questions:'      => [['GET'],  'Question'],
    'otp:send'        => [['POST'], 'Otp'],
    'otp:verify'      => [['POST'], 'Otp'],
    'chat:'           => [['POST'], 'Chat'],
    'chat:quota'      => [['GET'],  'Chat'],
    'quiz:check'      => [['POST'], 'Quiz'],
    'quiz:submit'     => [['POST'], 'Quiz'],
    'users:sync'      => [['POST'], 'User'],
    'users:mistakes'  => [['GET'],  'User'],
    'srs:queue'       => [['GET'],  'Srs'],
    'srs:review'      => [['POST'], 'Srs'],
    'srs:claim-heart' => [['POST'], 'Srs'],
    'avatar:'         => [['POST'], 'Avatar'],
];

$routeKey = $resource . ':' . $sub;
if (!isset($routes[$routeKey])) {
    jsonResponse(['error' => 'Endpoint not found'], 404);
    exit;
}

[$allowedMethods, $target] = $routes[$routeKey];
if (!in_array($method, $allowedMethods, true)) {
    header('Allow: ' . implode(', ', array_merge($allowedMethods, ['OPTIONS'])));
    jsonResponse(['error' => 'Method not allowed'], 405);
    exit;
}

require_once __DIR__ . '/config/database.php';

try {
    if ($target === 'health') {
        $db->query('SELECT 1')->fetchColumn();
        jsonResponse(['status' => 'ok', 'database' => 'connected']);
    } else {
        require __DIR__ . '/controllers/' . $target . 'Controller.php';
    }
} catch (Throwable $e) {
    error_log('HisuESL API: ' . $e->getMessage());
    if (!headers_sent()) {
        jsonResponse(['error' => 'Lỗi hệ thống máy chủ. Vui lòng thử lại sau.'], 500);
    }
}
