<?php
/**
 * Exports a clean, reproducible, thesis-ready `hisuesl_db.sql` dump from the
 * live MySQL database:
 * - Includes DDL (`CREATE TABLE`) for all 12 tables (UTF-8 / utf8mb4)
 * - Includes clean curriculum & sequence data (`topics`, `vocabularies`,
 *   `questions`, `id_sequences`) plus the canonical default `admin` account
 * - Excludes personal/runtime rows (`app_users`, `quiz_logs`, `user_mistakes`,
 *   `otp_codes`, `admin_login_attempts`, `api_rate_limits`, `learning_stats`)
 * - Automatically verifies by importing into a temporary MySQL database,
 *   checking row counts, 0 NULL CEFR, 0 missing IPA, then dropping the temp DB.
 *
 * Usage: C:\xampp\php\php.exe backend/scripts/export_clean_sql.php
 */
require_once __DIR__ . '/../config/database.php';
$targetPath = realpath(__DIR__ . '/../..') . DIRECTORY_SEPARATOR . 'hisuesl_db.sql';

// Explicit dependency-safe table order (parents before children)
$orderedTables = [
    'cefr_levels',
    'topics',
    'vocabularies',
    'questions',
    'id_sequences',
    'admin_users',
    'learning_stats',
    'app_users',
    'quiz_logs',
    'user_mistakes',
    'otp_codes',
    'admin_login_attempts',
    'api_rate_limits',
];

$actualTables = $db->query('SHOW TABLES')->fetchAll(PDO::FETCH_COLUMN);
$missing = array_diff($orderedTables, $actualTables);
if (!empty($missing)) {
    fwrite(STDERR, 'Missing expected tables: ' . implode(', ', $missing) . "\n");
    exit(1);
}
// Append any unexpected extra table if present
foreach ($actualTables as $t) {
    if (!in_array($t, $orderedTables, true)) {
        $orderedTables[] = $t;
    }
}

$dataTables = ['cefr_levels', 'topics', 'vocabularies', 'questions', 'id_sequences'];

$lines = [];
$lines[] = '-- ============================================================================';
$lines[] = '-- HisuESL Clean Production/Thesis SQL Dump (Level 1 Complete)';
$lines[] = '-- Generated: ' . gmdate('Y-m-d H:i:s') . ' UTC';
$lines[] = '-- Includes: 13 tables, 4 CEFR levels (A1-B2), 8 topics, 566 vocabularies';
$lines[] = '--           (100% IPA & CEFR, standardized IDs v{unit}_{level}_{seq}),';
$lines[] = '--           400 CEFR questions (q{unit}_{level}_{seq}), id_sequences,';
$lines[] = '--           and default super_admin (admin / admin).';
$lines[] = '-- Excludes: runtime/test learner logs, OTP codes, rate-limit counters.';
$lines[] = '-- ============================================================================';
$lines[] = '';
$lines[] = 'CREATE DATABASE IF NOT EXISTS `hisuesl_db`';
$lines[] = '  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;';
$lines[] = 'USE `hisuesl_db`;';
$lines[] = '';
$lines[] = 'SET NAMES utf8mb4;';
$lines[] = 'SET FOREIGN_KEY_CHECKS = 0;';
$lines[] = 'SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";';
$lines[] = '';

$counts = [];
foreach ($orderedTables as $table) {
    $createRow = $db->query("SHOW CREATE TABLE `{$table}`")->fetch(PDO::FETCH_ASSOC);
    $createSql = $createRow['Create Table'] ?? '';
    // Normalize MariaDB/MySQL8-specific DDL so the dump imports cleanly on TiDB Cloud, MySQL 8, and MariaDB
    $createSql = str_replace('COLLATE=utf8mb4_0900_ai_ci', 'COLLATE=utf8mb4_unicode_ci', $createSql);
    $createSql = preg_replace('/`options`\s+longtext\s+CHARACTER SET utf8mb4\s+COLLATE utf8mb4_bin(?:\s+DEFAULT NULL)?/i', '`options` json DEFAULT NULL', $createSql);
    $createSql = preg_replace('/,\s*CONSTRAINT\s+`[^`]+`\s+CHECK\s*\(json_valid\(`options`\)\)/i', '', $createSql);
    // Reset AUTO_INCREMENT on empty runtime tables for clean fresh installs
    if (!in_array($table, $dataTables, true) && $table !== 'admin_users') {
        $createSql = preg_replace('/\s+AUTO_INCREMENT=\d+/', '', $createSql);
    }

    $lines[] = "-- ----------------------------------------------------------------------------";
    $lines[] = "-- Table structure for `{$table}`";
    $lines[] = "-- ----------------------------------------------------------------------------";
    $lines[] = "DROP TABLE IF EXISTS `{$table}`;";
    $lines[] = $createSql . ';';
    $lines[] = '';

    if (in_array($table, $dataTables, true)) {
        $orderBy = match ($table) {
            'topics' => 'ORDER BY id ASC',
            'vocabularies' => "ORDER BY unit_id ASC, FIELD(cefr_level,'A1','A2','B1','B2'), id ASC",
            'questions' => "ORDER BY unit_id ASC, FIELD(cefr_level,'A1','A2','B1','B2'), id ASC",
            default => '',
        };
        $rows = $db->query("SELECT * FROM `{$table}` {$orderBy}")->fetchAll(PDO::FETCH_ASSOC);
        $counts[$table] = count($rows);
        if (!empty($rows)) {
            $cols = array_keys($rows[0]);
            $colList = implode(', ', array_map(static fn($c) => "`{$c}`", $cols));
            $lines[] = "-- Seed data for `{$table}` (" . count($rows) . ' rows)';
            foreach (array_chunk($rows, 50) as $chunk) {
                $valueTuples = [];
                foreach ($chunk as $row) {
                    $vals = [];
                    foreach ($cols as $c) {
                        $v = $row[$c];
                        if ($v === null) {
                            $vals[] = 'NULL';
                        } elseif (is_int($v) || is_float($v)) {
                            $vals[] = (string) $v;
                        } else {
                            $vals[] = $db->quote((string) $v);
                        }
                    }
                    $valueTuples[] = '(' . implode(', ', $vals) . ')';
                }
                $lines[] = "INSERT INTO `{$table}` ({$colList}) VALUES";
                $lines[] = implode(",\n", $valueTuples) . ';';
            }
            $lines[] = '';
        }
    } elseif ($table === 'admin_users') {
        $lines[] = '-- Default super_admin account (username: admin / password: admin)';
        $lines[] = "INSERT INTO `admin_users` (`username`, `password`, `role`, `is_active`) VALUES";
        $lines[] = "('admin', '\$2y\$10\$1ZZ9Aa4RYNJdnfrMTOSYNeUv14h9vUiPRoNZxxYTcnyzHbxD642YO', 'super_admin', 1);";
        $lines[] = '';
        $counts[$table] = 1;
    } else {
        $counts[$table] = 0;
    }
}

$lines[] = 'SET FOREIGN_KEY_CHECKS = 1;';
$lines[] = '';

$sql = implode("\n", $lines);
file_put_contents($targetPath, $sql);
echo 'Exported ' . number_format(strlen($sql)) . " bytes to {$targetPath}\n";

// --- Verify clean import into an isolated temporary MySQL database ---
$tmpDb = 'hisuesl_db_verify_tmp';
$verifySql = str_replace('`hisuesl_db`', "`{$tmpDb}`", $sql);

$db->exec("DROP DATABASE IF EXISTS `{$tmpDb}`");
try {
    // Use mysqli::multi_query or clean PDO statement split? Use mysqli for exact MySQL multi-statement execution!
    $host = envValue('DB_HOST', '127.0.0.1');
    $port = (int) envValue('DB_PORT', '3306');
    $user = envValue('DB_USER', 'root');
    $pass = envValue('DB_PASS', '');

    $mysqli = mysqli_init();
    if (!$mysqli || !$mysqli->real_connect($host, $user, $pass, '', $port)) {
        throw new RuntimeException('Cannot connect via mysqli for import verification: ' . mysqli_connect_error());
    }
    $mysqli->set_charset('utf8mb4');
    if (!$mysqli->multi_query($verifySql)) {
        throw new RuntimeException('SQL import failed: ' . $mysqli->error);
    }
    do {
        if ($res = $mysqli->store_result()) {
            $res->free();
        }
        if ($mysqli->errno) {
            throw new RuntimeException('SQL import error: ' . $mysqli->error);
        }
    } while ($mysqli->more_results() && $mysqli->next_result());
    $mysqli->close();

    // Run integrity assertions against the freshly imported temp DB
    $vTables = $db->query("SHOW TABLES FROM `{$tmpDb}`")->fetchAll(PDO::FETCH_COLUMN);
    $vCefr = (int) $db->query("SELECT COUNT(*) FROM `{$tmpDb}`.`cefr_levels`")->fetchColumn();
    $vTopics = (int) $db->query("SELECT COUNT(*) FROM `{$tmpDb}`.`topics`")->fetchColumn();
    $vVocabs = (int) $db->query("SELECT COUNT(*) FROM `{$tmpDb}`.`vocabularies`")->fetchColumn();
    $vQuestions = (int) $db->query("SELECT COUNT(*) FROM `{$tmpDb}`.`questions`")->fetchColumn();
    $vNullVocabCefr = (int) $db->query("SELECT COUNT(*) FROM `{$tmpDb}`.`vocabularies` WHERE cefr_level IS NULL")->fetchColumn();
    $vNullQuestionCefr = (int) $db->query("SELECT COUNT(*) FROM `{$tmpDb}`.`questions` WHERE cefr_level IS NULL")->fetchColumn();
    $vMissingIpa = (int) $db->query("SELECT COUNT(*) FROM `{$tmpDb}`.`vocabularies` WHERE pronunciation IS NULL OR TRIM(pronunciation) = ''")->fetchColumn();
    $vAdmins = (int) $db->query("SELECT COUNT(*) FROM `{$tmpDb}`.`admin_users`")->fetchColumn();

    echo "Verified fresh import into `{$tmpDb}`:\n";
    echo "  Tables: " . count($vTables) . "\n";
    echo "  cefr_levels={$vCefr}, topics={$vTopics}, vocabularies={$vVocabs}, questions={$vQuestions}, admin_users={$vAdmins}\n";
    echo "  nullVocabCefr={$vNullVocabCefr}, nullQuestionCefr={$vNullQuestionCefr}, missingIpa={$vMissingIpa}\n";

    if (count($vTables) < 13 || $vCefr !== 4 || $vTopics !== 8 || $vVocabs !== 566 || $vQuestions !== 400
        || $vNullVocabCefr !== 0 || $vNullQuestionCefr !== 0 || $vMissingIpa !== 0 || $vAdmins !== 1) {
        throw new RuntimeException('Integrity assertion failed on imported SQL dump!');
    }
    echo "PASS: hisuesl_db.sql imported cleanly and passed all integrity checks!\n";
} finally {
    $db->exec("DROP DATABASE IF EXISTS `{$tmpDb}`");
}
