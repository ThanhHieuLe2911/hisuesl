<?php
require_once __DIR__ . '/../services/FirebaseAuthService.php';
require_once __DIR__ . '/../services/RateLimiter.php';

try {
    $user = FirebaseAuthService::requireUser($db);
    RateLimiter::check($db, 'avatar:' . $user['uid'], 20, 3600);

    $maxBytes = 512 * 1024; // 512 KB max after client compression
    $binary = null;

    if (!empty($_FILES['avatar']) && ($_FILES['avatar']['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_OK) {
        if ((int) $_FILES['avatar']['size'] > $maxBytes) {
            throw new InvalidArgumentException('Ảnh đại diện tối đa 512KB.');
        }
        $binary = file_get_contents($_FILES['avatar']['tmp_name']);
    } else {
        $body = jsonInput();
        $b64 = trim((string) ($body['image_base64'] ?? ''));
        if ($b64 === '') {
            throw new InvalidArgumentException('Thiếu dữ liệu ảnh đại diện (multipart avatar hoặc image_base64).');
        }
        if (str_contains($b64, ',')) {
            $b64 = substr($b64, strpos($b64, ',') + 1);
        }
        $decoded = base64_decode($b64, true);
        if ($decoded === false || strlen($decoded) === 0) {
            throw new InvalidArgumentException('Dữ liệu ảnh Base64 không hợp lệ.');
        }
        if (strlen($decoded) > $maxBytes) {
            throw new InvalidArgumentException('Ảnh đại diện tối đa 512KB.');
        }
        $binary = $decoded;
    }

    if (!is_string($binary) || strlen($binary) === 0) {
        throw new InvalidArgumentException('Không đọc được nội dung ảnh.');
    }

    $finfo = new finfo(FILEINFO_MIME_TYPE);
    $mime = (string) $finfo->buffer($binary);
    $extMap = [
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
    ];
    if (!isset($extMap[$mime])) {
        throw new InvalidArgumentException('Chỉ hỗ trợ ảnh định dạng JPG, PNG hoặc WebP.');
    }
    $ext = $extMap[$mime];

    $uploadDir = __DIR__ . '/../uploads/avatars';
    if (!is_dir($uploadDir) && !mkdir($uploadDir, 0770, true)) {
        throw new RuntimeException('Không thể tạo thư mục lưu ảnh đại diện.', 500);
    }

    // Safe deterministic filename per user UID (overwrite old avatar to save disk space)
    $safeName = hash('sha256', $user['uid']);
    foreach (['jpg', 'png', 'webp'] as $oldExt) {
        $oldFile = $uploadDir . '/' . $safeName . '.' . $oldExt;
        if (is_file($oldFile)) @unlink($oldFile);
    }

    $targetFile = $uploadDir . '/' . $safeName . '.' . $ext;
    if (file_put_contents($targetFile, $binary, LOCK_EX) === false) {
        throw new RuntimeException('Không thể lưu ảnh đại diện trên máy chủ.', 500);
    }

    // Relative path with cache-busting timestamp so clients always display the newest avatar
    $relativePath = 'uploads/avatars/' . $safeName . '.' . $ext . '?v=' . time();

    // Update app_users if synced
    $db->prepare('UPDATE app_users SET avatar_url = ?, last_active_at = NOW() WHERE uid = ?')
        ->execute([$relativePath, $user['uid']]);

    jsonResponse([
        'success' => true,
        'avatar_url' => $relativePath,
        'size' => strlen($binary),
        'mime' => $mime,
    ], 200);
} catch (InvalidArgumentException $e) {
    jsonResponse(['error' => $e->getMessage()], 400);
} catch (RuntimeException $e) {
    $code = $e->getCode();
    jsonResponse(['error' => $e->getMessage()], ($code >= 400 && $code < 600) ? $code : 500);
}
