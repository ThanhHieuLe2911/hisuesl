<?php
date_default_timezone_set('Asia/Ho_Chi_Minh');

// Process environment takes precedence, so CLI checks can use an isolated database.
$envFile = __DIR__ . '/../.env';
if (is_file($envFile)) {
    foreach (file($envFile, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) as $line) {
        $line = trim($line);
        if ($line === '' || $line[0] === '#' || strpos($line, '=') === false) continue;
        [$key, $value] = array_map('trim', explode('=', $line, 2));
        $_ENV[$key] = trim($value, "\"'");
    }
}

function envValue(string $key, string $default = ''): string {
    $value = getenv($key);
    return $value !== false ? $value : ($_ENV[$key] ?? $default);
}

function connectDatabase(?string $database = null): PDO {
    $host = envValue('DB_HOST', '127.0.0.1');
    $port = envValue('DB_PORT', '3306');
    $database = $database ?? envValue('DB_NAME', 'hisuesl_db');
    if (!ctype_digit($port) || !preg_match('/^[a-zA-Z0-9_]+$/', $database)) {
        throw new RuntimeException('Invalid database name or port.');
    }

    $options = [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
        PDO::ATTR_STRINGIFY_FETCHES => false,
        PDO::ATTR_TIMEOUT => 8,
    ];
    if (defined('PDO::MYSQL_ATTR_INIT_COMMAND')) {
        $options[PDO::MYSQL_ATTR_INIT_COMMAND] = "SET time_zone = '+07:00'";
    }

    // Optional TLS for managed cloud MySQL (TiDB Cloud Serverless, Aiven, etc.)
    $sslMode = strtolower(trim(envValue('DB_SSL', '')));
    $sslCa = trim(envValue('DB_SSL_CA', ''));
    $isCloudSsl = $sslCa !== '' || in_array($sslMode, ['1', 'true', 'yes', 'required', 'on'], true);
    if ($isCloudSsl) {
        if ($sslCa === '') {
            foreach (['/etc/ssl/certs/ca-certificates.crt', '/etc/pki/tls/certs/ca-bundle.crt'] as $candidate) {
                if (is_file($candidate)) {
                    $sslCa = $candidate;
                    break;
                }
            }
        }
        if ($sslCa !== '' && defined('PDO::MYSQL_ATTR_SSL_CA')) {
            $options[PDO::MYSQL_ATTR_SSL_CA] = $sslCa;
            if (defined('PDO::MYSQL_ATTR_SSL_VERIFY_SERVER_CERT')) {
                $options[PDO::MYSQL_ATTR_SSL_VERIFY_SERVER_CERT] = true;
            }
        }
    }

    // Reuse TLS MySQL connection across Apache requests in cloud production (saves ~150-300ms TLS handshake/request)
    $usePersistent = PHP_SAPI !== 'cli' && $isCloudSsl && envValue('DB_PERSISTENT', '1') !== '0';
    if ($usePersistent) {
        $options[PDO::ATTR_PERSISTENT] = true;
    }

    $dsn = "mysql:host=$host;port=$port;dbname=$database;charset=utf8mb4";
    $user = envValue('DB_USER', 'root');
    $pass = envValue('DB_PASS');
    $pdo = new PDO($dsn, $user, $pass, $options);

    if ($usePersistent) {
        try {
            $pdo->query('SELECT 1');
        } catch (PDOException) {
            unset($options[PDO::ATTR_PERSISTENT]);
            $pdo = new PDO($dsn, $user, $pass, $options);
        }
    }

    return $pdo;
}
