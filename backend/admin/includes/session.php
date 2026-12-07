<?php
if (session_status() === PHP_SESSION_NONE) {
    session_start(['cookie_httponly' => true, 'cookie_samesite' => 'Lax']);
}

function adminUrl(string $path = ''): string {
    $script = str_replace('\\', '/', $_SERVER['SCRIPT_NAME'] ?? '');
    $position = strpos($script, '/admin/');
    $base = $position === false ? '/hisuesl_backend/admin' : substr($script, 0, $position) . '/admin';
    return $base . '/' . ltrim($path, '/');
}

function csrfToken(): string {
    if (empty($_SESSION['csrf_token'])) $_SESSION['csrf_token'] = bin2hex(random_bytes(32));
    return $_SESSION['csrf_token'];
}

function csrfField(): string {
    return '<input type="hidden" name="csrf_token" value="' . htmlspecialchars(csrfToken(), ENT_QUOTES, 'UTF-8') . '">';
}

function verifyCsrf(): void {
    $token = $_POST['csrf_token'] ?? '';
    if (!is_string($token) || !hash_equals(csrfToken(), $token)) {
        http_response_code(403);
        exit('Phiên làm việc không hợp lệ. Hãy tải lại trang và thử lại.');
    }
}

function formValues(array $defaults): array {
    foreach ($defaults as $key => $value) {
        $defaults[$key] = isset($_POST[$key]) && is_scalar($_POST[$key]) ? trim((string) $_POST[$key]) : '';
    }
    return $defaults;
}

function queryText(string $key): string {
    $value = $_GET[$key] ?? '';
    if (!is_string($value)) { http_response_code(400); exit('Tham số truy vấn không hợp lệ.'); }
    return trim($value);
}

function adminError(Throwable $e): string {
    if ($e instanceof InvalidArgumentException) return $e->getMessage();
    error_log('HisuESL admin: ' . $e->getMessage());
    return 'Không lưu được dữ liệu. Kiểm tra kết nối, cấu trúc database hoặc ID bị trùng.';
}
