<?php
require_once __DIR__ . '/../config/environment.php';

/**
 * Verifies Firebase ID Tokens (JWT RS256) using Google's public x509 certificates
 * cached on disk, with zero external dependencies and zero Firebase billing required.
 */
final class FirebaseAuthService {
    private const CERTS_URL = 'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';
    private const CACHE_FILE = __DIR__ . '/../storage/cache/firebase_certs.json';
    private static ?array $memoryCache = null;

    public static function requireUser(PDO $db): array {
        $header = self::authorizationHeader();
        if (!preg_match('/^Bearer\s+(.+)$/i', $header, $match)) {
            throw new RuntimeException('Thiếu token xác thực (Authorization: Bearer).', 401);
        }
        $claims = self::verifyIdToken(trim($match[1]));
        $uid = (string) $claims['uid'];

        // Check lock status & enrich verified claims with synced learner profile from MySQL
        $stmt = $db->prepare('SELECT is_locked, display_name, cefr_level FROM app_users WHERE uid = ?');
        $stmt->execute([$uid]);
        $row = $stmt->fetch();
        if ($row && (int) $row['is_locked'] === 1) {
            throw new RuntimeException('Tài khoản của bạn đã bị quản trị viên tạm khóa.', 403);
        }
        if ($row) {
            if (trim((string) ($row['display_name'] ?? '')) !== '') {
                $claims['name'] = trim((string) $row['display_name']);
            }
            if (trim((string) ($row['cefr_level'] ?? '')) !== '') {
                $claims['cefr_level'] = strtoupper(trim((string) $row['cefr_level']));
            }
        }
        return $claims;
    }

    public static function optionalUser(PDO $db): ?array {
        $header = self::authorizationHeader();
        if ($header === '') return null;
        return self::requireUser($db);
    }

    public static function verifyIdToken(string $jwt): array {
        $parts = explode('.', $jwt);
        if (count($parts) !== 3) {
            throw new RuntimeException('Token xác thực không đúng định dạng.', 401);
        }
        [$headB64, $payloadB64, $sigB64] = $parts;
        $header = json_decode(self::base64UrlDecode($headB64), true);
        $payload = json_decode(self::base64UrlDecode($payloadB64), true);
        $signature = self::base64UrlDecode($sigB64);

        if (!is_array($header) || !is_array($payload) || $signature === '') {
            throw new RuntimeException('Token xác thực không hợp lệ.', 401);
        }

        $alg = (string) ($header['alg'] ?? '');
        $signingInput = $headB64 . '.' . $payloadB64;

        // Isolated test-only HS256 verifier (disabled unless APP_TEST_AUTH_SECRET is explicitly set in test env)
        $testSecret = envValue('APP_TEST_AUTH_SECRET');
        if ($testSecret !== '' && $alg === 'HS256') {
            $expected = hash_hmac('sha256', $signingInput, $testSecret, true);
            if (!hash_equals($expected, $signature)) {
                throw new RuntimeException('Chữ ký token kiểm thử không hợp lệ.', 401);
            }
        } else {
            if ($alg !== 'RS256' || empty($header['kid'])) {
                throw new RuntimeException('Thuật toán hoặc khóa ký token không hợp lệ.', 401);
            }
            $cert = self::getCertificate((string) $header['kid']);
            if ($cert === null) {
                throw new RuntimeException('Không tìm thấy chứng thư xác thực cho token.', 401);
            }
            $pubKey = openssl_pkey_get_public($cert);
            if ($pubKey === false) {
                throw new RuntimeException('Không đọc được khóa công khai xác thực.', 500);
            }
            $ok = openssl_verify($signingInput, $signature, $pubKey, OPENSSL_ALGO_SHA256);
            if ($ok !== 1) {
                throw new RuntimeException('Chữ ký Firebase ID Token không hợp lệ.', 401);
            }
        }

        $projectId = envValue('FIREBASE_PROJECT_ID', 'hisu-esl');
        $now = time();
        $exp = (int) ($payload['exp'] ?? 0);
        $iat = (int) ($payload['iat'] ?? 0);
        $aud = (string) ($payload['aud'] ?? '');
        $iss = (string) ($payload['iss'] ?? '');
        $sub = (string) ($payload['sub'] ?? '');

        if ($exp <= $now) {
            throw new RuntimeException('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.', 401);
        }
        if ($iat > $now + 300) {
            throw new RuntimeException('Thời gian cấp token không hợp lệ.', 401);
        }
        if ($aud !== $projectId) {
            throw new RuntimeException('Token không thuộc dự án HisuESL.', 401);
        }
        if ($iss !== 'https://securetoken.google.com/' . $projectId) {
            throw new RuntimeException('Nguồn phát hành token không hợp lệ.', 401);
        }
        if ($sub === '' || strlen($sub) > 128) {
            throw new RuntimeException('UID người dùng không hợp lệ.', 401);
        }

        return [
            'uid' => $sub,
            'email' => (string) ($payload['email'] ?? ''),
            'name' => (string) ($payload['name'] ?? ''),
            'email_verified' => (bool) ($payload['email_verified'] ?? false),
            'exp' => $exp,
        ];
    }

    private static function cacheFilePath(): string {
        $dir = dirname(self::CACHE_FILE);
        if (!is_dir($dir)) {
            @mkdir($dir, 0770, true);
        }
        if (is_dir($dir) && is_writable($dir)) {
            return self::CACHE_FILE;
        }
        return rtrim(sys_get_temp_dir(), '/\\') . DIRECTORY_SEPARATOR . 'hisuesl_firebase_certs.json';
    }

    private static function getCertificate(string $kid): ?string {
        $now = time();
        if (self::$memoryCache !== null
            && isset(self::$memoryCache['certs'][$kid])
            && (self::$memoryCache['expires_at'] ?? 0) > $now) {
            return self::$memoryCache['certs'][$kid];
        }
        $cached = self::readCachedCerts();
        if (isset($cached['certs'][$kid]) && ($cached['expires_at'] ?? 0) > $now) {
            self::$memoryCache = $cached;
            return $cached['certs'][$kid];
        }
        $fresh = self::fetchCerts();
        if (isset($fresh[$kid])) {
            return $fresh[$kid];
        }
        return null;
    }

    private static function readCachedCerts(): array {
        $file = self::cacheFilePath();
        if (!is_file($file)) return [];
        $data = json_decode((string) @file_get_contents($file), true);
        return is_array($data) ? $data : [];
    }

    private static function fetchCerts(): array {
        $ch = curl_init(self::CERTS_URL);
        $maxAge = 3600;
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 10,
            CURLOPT_HEADERFUNCTION => static function ($ch, $headerLine) use (&$maxAge) {
                if (preg_match('/^cache-control:.*max-age=(\d+)/i', trim($headerLine), $m)) {
                    $maxAge = max(300, (int) $m[1]);
                }
                return strlen($headerLine);
            },
        ]);
        $body = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($code !== 200 || !is_string($body)) {
            $cached = self::readCachedCerts();
            return $cached['certs'] ?? [];
        }
        $certs = json_decode($body, true);
        if (!is_array($certs)) return [];

        $payload = ['expires_at' => time() + $maxAge, 'certs' => $certs];
        self::$memoryCache = $payload;
        $file = self::cacheFilePath();
        @file_put_contents(
            $file,
            json_encode($payload, JSON_UNESCAPED_SLASHES),
            LOCK_EX
        );
        return $certs;
    }

    private static function authorizationHeader(): string {
        if (!empty($_SERVER['HTTP_AUTHORIZATION'])) return trim((string) $_SERVER['HTTP_AUTHORIZATION']);
        if (!empty($_SERVER['REDIRECT_HTTP_AUTHORIZATION'])) return trim((string) $_SERVER['REDIRECT_HTTP_AUTHORIZATION']);
        if (function_exists('getallheaders')) {
            foreach (getallheaders() as $k => $v) {
                if (strtolower((string) $k) === 'authorization') return trim((string) $v);
            }
        }
        return '';
    }

    private static function base64UrlDecode(string $input): string {
        $remainder = strlen($input) % 4;
        if ($remainder) $input .= str_repeat('=', 4 - $remainder);
        $decoded = base64_decode(strtr($input, '-_', '+/'), true);
        return $decoded === false ? '' : $decoded;
    }
}
