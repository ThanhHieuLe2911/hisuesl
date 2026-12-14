<?php
/**
 * One-shot CLI helper to migrate existing local XAMPP learner profiles and
 * analytics (`app_users`, `quiz_logs`, `user_mistakes`, `learning_stats`) to
 * TiDB Cloud `hisuesl_db` safely and idempotently over TLS.
 *
 * - Strips local disk avatar paths (`uploads/avatars/...`) to NULL so Admin
 *   never shows broken 404 thumbnails on Render; learners simply pick a new
 *   avatar once in the app to store it permanently on Cloudinary.
 * - Excludes transient security tables (`otp_codes`, `admin_login_attempts`,
 *   `api_rate_limits`).
 *
 * Usage (PowerShell):
 *   C:\xampp\php\php.exe backend/scripts/sync_learner_data_to_tidb.php
 */
if (PHP_SAPI !== 'cli') {
    http_response_code(403);
    exit('CLI only');
}

require_once __DIR__ . '/../config/environment.php';

function promptInput(string $label, string $default = ''): string {
    $suffix = $default !== '' ? " [{$default}]" : '';
    echo "{$label}{$suffix}: ";
    $line = fgets(STDIN);
    $val = $line === false ? '' : trim($line);
    return $val !== '' ? $val : $default;
}

echo "=== Dong bo du lieu hoc vien & thong ke tu XAMPP len TiDB Cloud ===\n";
$localDb = connectDatabase();

$host = getenv('TIDB_HOST') ?: promptInput('1. TiDB Host', 'gateway01.ap-southeast-1.prod.aws.tidbcloud.com');
$port = (int) (getenv('TIDB_PORT') ?: promptInput('2. TiDB Port', '4000'));
$user = getenv('TIDB_USER') ?: promptInput('3. TiDB User (vd xxxxx.root)');
$pass = getenv('TIDB_PASS') ?: promptInput('4. TiDB Password');

if ($host === '' || $user === '' || $pass === '') {
    fwrite(STDERR, "Thieu thong tin Host, User hoac Password.\n");
    exit(1);
}

$caCandidates = [
    getenv('DB_SSL_CA') ?: '',
    'C:\\xampp\\apache\\bin\\curl-ca-bundle.crt',
    'C:\\xampp\\phpMyAdmin\\vendor\\composer\\ca-bundle\\res\\cacert.pem',
    '/etc/ssl/certs/ca-certificates.crt',
    '/etc/pki/tls/certs/ca-bundle.crt',
];
$caFile = null;
foreach ($caCandidates as $candidate) {
    if ($candidate !== '' && is_file($candidate)) {
        $caFile = $candidate;
        break;
    }
}
if ($caFile === null) {
    fwrite(STDERR, "Khong tim thay chung chi SSL CA tren may.\n");
    exit(1);
}

echo "\nDang ket noi TLS toi {$host}:{$port} ...\n";
$cloudDb = new PDO(
    "mysql:host={$host};port={$port};dbname=hisuesl_db;charset=utf8mb4",
    $user,
    $pass,
    [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
        PDO::ATTR_TIMEOUT => 15,
        PDO::MYSQL_ATTR_SSL_CA => $caFile,
        PDO::MYSQL_ATTR_SSL_VERIFY_SERVER_CERT => true,
    ]
);
echo "Ket noi TiDB Cloud thanh cong! Dang dong bo 4 bang...\n";

$cloudDb->beginTransaction();
try {
    // 1. app_users (convert non-HTTP local disk avatar paths to NULL to avoid 404 on Render)
    $users = $localDb->query('SELECT * FROM app_users')->fetchAll();
    $uStmt = $cloudDb->prepare('INSERT INTO app_users
        (uid, email, display_name, cefr_level, avatar_url, points, total_points, day_streak, hearts, is_locked, created_at, last_active_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            email = VALUES(email),
            display_name = VALUES(display_name),
            cefr_level = COALESCE(VALUES(cefr_level), cefr_level),
            points = GREATEST(points, VALUES(points)),
            total_points = GREATEST(total_points, VALUES(total_points)),
            day_streak = GREATEST(day_streak, VALUES(day_streak)),
            hearts = VALUES(hearts),
            last_active_at = GREATEST(last_active_at, VALUES(last_active_at))');
    foreach ($users as $u) {
        $avatar = trim((string) ($u['avatar_url'] ?? ''));
        $cloudAvatar = ($avatar !== '' && str_starts_with($avatar, 'http')) ? $avatar : null;
        $uStmt->execute([
            $u['uid'], $u['email'], $u['display_name'], $u['cefr_level'], $cloudAvatar,
            (int) $u['points'], (int) $u['total_points'], (int) $u['day_streak'],
            (int) $u['hearts'], (int) $u['is_locked'], $u['created_at'], $u['last_active_at'],
        ]);
    }

    // 2. quiz_logs (idempotent by unique attempt_id)
    $logs = $localDb->query('SELECT * FROM quiz_logs ORDER BY id ASC')->fetchAll();
    $lStmt = $cloudDb->prepare('INSERT IGNORE INTO quiz_logs
        (attempt_id, user_uid, unit_id, cefr_level, correct_count, total_questions, accuracy, passed, points_earned, max_streak, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)');
    foreach ($logs as $l) {
        $lStmt->execute([
            $l['attempt_id'], $l['user_uid'], (int) $l['unit_id'], $l['cefr_level'],
            (int) $l['correct_count'], (int) $l['total_questions'], $l['accuracy'],
            (int) $l['passed'], (int) $l['points_earned'], (int) $l['max_streak'], $l['created_at'],
        ]);
    }

    // 3. user_mistakes (idempotent by unique (user_uid, question_id))
    $mistakes = $localDb->query('SELECT * FROM user_mistakes ORDER BY id ASC')->fetchAll();
    $mStmt = $cloudDb->prepare('INSERT INTO user_mistakes
        (user_uid, question_id, unit_id, cefr_level, wrong_count, correct_streak, ease_factor, interval_days, next_review_at, last_wrong_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            wrong_count = GREATEST(wrong_count, VALUES(wrong_count)),
            last_wrong_at = GREATEST(last_wrong_at, VALUES(last_wrong_at))');
    foreach ($mistakes as $m) {
        $mStmt->execute([
            $m['user_uid'], $m['question_id'], (int) $m['unit_id'], $m['cefr_level'],
            (int) $m['wrong_count'], (int) $m['correct_streak'], $m['ease_factor'],
            (int) $m['interval_days'], $m['next_review_at'], $m['last_wrong_at'],
        ]);
    }

    // 4. learning_stats (idempotent by primary key stat_date)
    $stats = $localDb->query('SELECT * FROM learning_stats ORDER BY stat_date ASC')->fetchAll();
    $sStmt = $cloudDb->prepare('INSERT INTO learning_stats
        (stat_date, new_users, quizzes_taken, total_points)
        VALUES (?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            new_users = GREATEST(new_users, VALUES(new_users)),
            quizzes_taken = GREATEST(quizzes_taken, VALUES(quizzes_taken)),
            total_points = GREATEST(total_points, VALUES(total_points))');
    foreach ($stats as $s) {
        $sStmt->execute([
            $s['stat_date'], (int) $s['new_users'], (int) $s['quizzes_taken'], (int) $s['total_points'],
        ]);
    }

    $cloudDb->commit();
} catch (Throwable $e) {
    if ($cloudDb->inTransaction()) $cloudDb->rollBack();
    fwrite(STDERR, 'Loi khi dong bo du lieu: ' . $e->getMessage() . "\n");
    exit(1);
}

echo "\n=== THANH CONG! DU LIEU HIEN CO TREN TIDB CLOUD ===\n";
foreach (['app_users', 'quiz_logs', 'user_mistakes', 'learning_stats'] as $t) {
    $cnt = (int) $cloudDb->query("SELECT COUNT(*) FROM `{$t}`")->fetchColumn();
    echo sprintf("  %-16s : %d dong\n", $t, $cnt);
}
echo "===================================================\n";
