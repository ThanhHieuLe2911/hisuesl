<?php
if (!headers_sent()) {
    header('X-Frame-Options: SAMEORIGIN');
    header('X-Content-Type-Options: nosniff');
    header('Referrer-Policy: same-origin');
}

if (session_status() === PHP_SESSION_NONE) {
    $isHttps = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off')
        || (($_SERVER['SERVER_PORT'] ?? '') == 443)
        || strtolower((string) ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '')) === 'https';
    session_start([
        'cookie_httponly' => true,
        'cookie_secure' => $isHttps,
        'cookie_samesite' => 'Lax',
    ]);
}

// Idle session timeout (2 hours)
if (isset($_SESSION['admin_id'])) {
    $now = time();
    $last = (int) ($_SESSION['last_activity'] ?? $now);
    if (($now - $last) > 7200) {
        $_SESSION = [];
        session_destroy();
        session_start(['cookie_httponly' => true, 'cookie_samesite' => 'Lax']);
        $_SESSION['flash_error'] = 'Phiên đăng nhập đã hết hạn do không hoạt động. Vui lòng đăng nhập lại.';
    } else {
        $_SESSION['last_activity'] = $now;
    }
}

function adminUrl(string $path = ''): string {
    $script = str_replace('\\', '/', $_SERVER['SCRIPT_NAME'] ?? '');
    $position = strpos($script, '/admin/');
    $base = $position === false ? '/hisuesl_backend/admin' : substr($script, 0, $position) . '/admin';
    return $base . '/' . ltrim($path, '/');
}

function backendBaseUrl(): string {
    $script = str_replace('\\', '/', $_SERVER['SCRIPT_NAME'] ?? '');
    $position = strpos($script, '/admin/');
    return $position === false ? '/hisuesl_backend' : substr($script, 0, $position);
}

function isSuperAdmin(): bool {
    return ($_SESSION['admin_role'] ?? 'super_admin') === 'super_admin';
}

function requireSuperAdmin(): void {
    if (!isSuperAdmin()) {
        http_response_code(403);
        exit('Bạn không có quyền truy cập chức năng này. Chỉ Quản trị viên cấp cao mới được phép thao tác.');
    }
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

function tableExists(PDO $db, string $table): bool {
    static $cache = [];
    $key = spl_object_id($db) . ':' . $table;
    if (isset($cache[$key])) return $cache[$key];
    $stmt = $db->prepare('SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = ?');
    $stmt->execute([$table]);
    return $cache[$key] = ((int) $stmt->fetchColumn() > 0);
}
