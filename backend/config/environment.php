<?php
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
    return new PDO(
        "mysql:host=$host;port=$port;dbname=$database;charset=utf8mb4",
        envValue('DB_USER', 'root'),
        envValue('DB_PASS'),
        [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
         PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
         PDO::ATTR_EMULATE_PREPARES => false,
         PDO::ATTR_STRINGIFY_FETCHES => false,
         PDO::ATTR_TIMEOUT => 5]
    );
}
