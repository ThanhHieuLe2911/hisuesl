<?php
/**
 * One-shot CLI helper to import the local `hisuesl_db.sql` dump into a remote
 * TiDB Cloud Serverless (or any TLS-enabled MySQL 8) instance without hitting
 * browser SQL Editor paste size limits.
 *
 * Usage (PowerShell):
 *   C:\xampp\php\php.exe backend/scripts/import_to_tidb.php
 */
if (PHP_SAPI !== 'cli') {
    http_response_code(403);
    exit('CLI only');
}

$sqlPath = realpath(__DIR__ . '/../../hisuesl_db.sql');
if (!$sqlPath || !is_file($sqlPath)) {
    fwrite(STDERR, "Khong tim thay file hisuesl_db.sql o thu muc goc du an.\n");
    exit(1);
}

function promptInput(string $label, string $default = ''): string {
    $suffix = $default !== '' ? " [{$default}]" : '';
    echo "{$label}{$suffix}: ";
    $line = fgets(STDIN);
    $val = $line === false ? '' : trim($line);
    return $val !== '' ? $val : $default;
}

echo "=== Nap du lieu hisuesl_db.sql len TiDB Cloud (TLS) ===\n";
$host = getenv('TIDB_HOST') ?: promptInput('1. TiDB Host (vd gateway01.ap-southeast-1.prod.aws.tidbcloud.com)');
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
    fwrite(STDERR, "Khong tim thay file chung chi SSL CA tren may.\n");
    exit(1);
}

echo "\nDang ket noi TLS toi {$host}:{$port} ...\n";
$mysqli = mysqli_init();
$mysqli->options(MYSQLI_OPT_CONNECT_TIMEOUT, 15);
$mysqli->ssl_set(null, null, $caFile, null, null);
if (!@$mysqli->real_connect($host, $user, $pass, '', $port, null, MYSQLI_CLIENT_SSL)) {
    fwrite(STDERR, 'Ket noi TiDB Cloud that bai: ' . $mysqli->connect_error . "\n");
    exit(1);
}
$mysqli->set_charset('utf8mb4');
echo "Ket noi thanh cong! Dang nap file hisuesl_db.sql (" . number_format(filesize($sqlPath)) . " bytes)...\n";

$sql = file_get_contents($sqlPath);
if ($sql === false || trim($sql) === '') {
    fwrite(STDERR, "Khong doc duoc noi dung hisuesl_db.sql.\n");
    exit(1);
}

if (!$mysqli->multi_query($sql)) {
    fwrite(STDERR, 'Loi khi nap SQL: ' . $mysqli->error . "\n");
    $mysqli->close();
    exit(1);
}

$stmtCount = 0;
do {
    $stmtCount++;
    if ($res = $mysqli->store_result()) {
        $res->free();
    }
    if ($mysqli->errno) {
        fwrite(STDERR, "Loi tai cau lenh #{$stmtCount}: {$mysqli->error}\n");
        $mysqli->close();
        exit(1);
    }
} while ($mysqli->more_results() && $mysqli->next_result());

// Verify counts right on TiDB Cloud
$tablesRes = $mysqli->query('SHOW TABLES FROM `hisuesl_db`');
$tableCount = $tablesRes ? $tablesRes->num_rows : 0;
$vocabs = (int) $mysqli->query('SELECT COUNT(*) FROM `hisuesl_db`.`vocabularies`')->fetch_row()[0];
$questions = (int) $mysqli->query('SELECT COUNT(*) FROM `hisuesl_db`.`questions`')->fetch_row()[0];
$topics = (int) $mysqli->query('SELECT COUNT(*) FROM `hisuesl_db`.`topics`')->fetch_row()[0];
$admins = (int) $mysqli->query('SELECT COUNT(*) FROM `hisuesl_db`.`admin_users`')->fetch_row()[0];
$mysqli->close();

echo "\n=== THANH CONG! KET QUA KIEM TRA TREN TIDB CLOUD ===\n";
echo "  Database : hisuesl_db\n";
echo "  Tables   : {$tableCount}/13\n";
echo "  Topics   : {$topics}\n";
echo "  Vocabs   : {$vocabs}\n";
echo "  Questions: {$questions}\n";
echo "  Admins   : {$admins}\n";
echo "====================================================\n";
