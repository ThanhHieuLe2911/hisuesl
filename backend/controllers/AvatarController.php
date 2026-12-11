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

    // Safe deterministic filename/public_id per user UID (overwrite old avatar to save space)
    $safeName = hash('sha256', $user['uid']);

    // Production cloud storage (Cloudinary Free) when configured — prevents avatar loss on ephemeral containers (Render Free)
    $cloudName = trim(envValue('CLOUDINARY_CLOUD_NAME', ''));
    $cloudKey = trim(envValue('CLOUDINARY_API_KEY', ''));
    $cloudSecret = trim(envValue('CLOUDINARY_API_SECRET', ''));

    if ($cloudName !== '' && $cloudKey !== '' && $cloudSecret !== '') {
        if (!function_exists('curl_init')) {
            throw new RuntimeException('Máy chủ chưa bật cURL để tải ảnh lên Cloudinary.', 500);
        }
        $timestamp = time();
        $folder = 'hisuesl_avatars';
        $sigPayload = "folder={$folder}&overwrite=true&public_id={$safeName}&timestamp={$timestamp}{$cloudSecret}";
        $signature = sha1($sigPayload);

        $ch = curl_init("https://api.cloudinary.com/v1_1/" . rawurlencode($cloudName) . "/image/upload");
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 20,
            CURLOPT_POSTFIELDS => [
                'file' => 'data:' . $mime . ';base64,' . base64_encode($binary),
                'folder' => $folder,
                'public_id' => $safeName,
                'overwrite' => 'true',
                'timestamp' => (string) $timestamp,
                'api_key' => $cloudKey,
                'signature' => $signature,
            ],
        ]);
        $rawRes = curl_exec($ch);
        $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $curlErr = curl_error($ch);
        curl_close($ch);

        $decodedRes = is_string($rawRes) ? json_decode($rawRes, true) : null;
        if ($httpCode < 200 || $httpCode >= 300 || !is_array($decodedRes) || empty($decodedRes['secure_url'])) {
            error_log('HisuESL Cloudinary upload failed: HTTP ' . $httpCode . ' ' . $curlErr . ' ' . (string) $rawRes);
            throw new RuntimeException('Không thể lưu ảnh đại diện lên kho lưu trữ đám mây.', 502);
        }
        $avatarUrl = (string) $decodedRes['secure_url'];
    } else {
        $uploadDir = __DIR__ . '/../uploads/avatars';
        if (!is_dir($uploadDir) && !mkdir($uploadDir, 0770, true)) {
            throw new RuntimeException('Không thể tạo thư mục lưu ảnh đại diện.', 500);
        }

        foreach (['jpg', 'png', 'webp'] as $oldExt) {
            $oldFile = $uploadDir . '/' . $safeName . '.' . $oldExt;
            if (is_file($oldFile)) @unlink($oldFile);
        }

        $targetFile = $uploadDir . '/' . $safeName . '.' . $ext;
        if (file_put_contents($targetFile, $binary, LOCK_EX) === false) {
            throw new RuntimeException('Không thể lưu ảnh đại diện trên máy chủ.', 500);
        }

        // Relative path with cache-busting timestamp so clients always display the newest avatar
        $avatarUrl = 'uploads/avatars/' . $safeName . '.' . $ext . '?v=' . time();
    }

    // Update app_users if synced
    $db->prepare('UPDATE app_users SET avatar_url = ?, last_active_at = NOW() WHERE uid = ?')
        ->execute([$avatarUrl, $user['uid']]);

    jsonResponse([
        'success' => true,
        'avatar_url' => $avatarUrl,
        'size' => strlen($binary),
        'mime' => $mime,
    ], 200);
} catch (InvalidArgumentException $e) {
    jsonResponse(['error' => $e->getMessage()], 400);
} catch (RuntimeException $e) {
    $code = $e->getCode();
    jsonResponse(['error' => $e->getMessage()], ($code >= 400 && $code < 600) ? $code : 500);
}
