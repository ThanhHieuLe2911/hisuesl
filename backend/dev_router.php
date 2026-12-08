<?php
// Local development only: php -S 127.0.0.1:8080 -t backend backend/dev_router.php
if (PHP_SAPI !== 'cli-server') { http_response_code(404); exit; }
$path = rawurldecode(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?? '/');
$prefix = '/hisuesl_backend';
if ($path === $prefix || str_starts_with($path, $prefix . '/')) $path = substr($path, strlen($prefix));
if ($path === '' || $path === '/') { header('Location: /admin/index.php'); exit; }
if ($path === '/admin' || $path === '/admin/') $path = '/admin/index.php';
if (preg_match('~^/api/[a-z0-9_-]+(?:/[a-z0-9_-]+)?/?$~i', $path)) { require __DIR__ . '/index.php'; exit; }
$file = realpath(__DIR__ . $path);
$root = realpath(__DIR__) . DIRECTORY_SEPARATOR;
if (!$file || !str_starts_with($file, $root) || !is_file($file)) { http_response_code(404); exit; }
if (preg_match('~^/admin/(?:[a-z]+/)?[a-z_]+\.php$~', $path)
    && !preg_match('~^/admin/(includes|partials)/~', $path)) {
    $_SERVER['SCRIPT_NAME'] = (str_starts_with(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH), $prefix . '/') ? $prefix : '') . $path;
    require $file; exit;
}
if (preg_match('~^/admin/assets/[a-z0-9_.-]+\.(css|js)$~i', $path)) {
    header('Content-Type: ' . (str_ends_with(strtolower($path), '.css') ? 'text/css' : 'application/javascript') . '; charset=utf-8');
    readfile($file); exit;
}
if (preg_match('~^/uploads/avatars/[a-f0-9]+\.(jpg|jpeg|png|webp)$~i', $path, $m)) {
    $mime = ['jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg', 'png' => 'image/png', 'webp' => 'image/webp'][strtolower($m[1])];
    header('Content-Type: ' . $mime);
    header('Cache-Control: public, max-age=86400');
    header('X-Content-Type-Options: nosniff');
    readfile($file); exit;
}
http_response_code(404);
