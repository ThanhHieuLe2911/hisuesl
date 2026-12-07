<?php
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/../config/environment.php';

try {
    $db = connectDatabase();
    $server = $db->query('SELECT VERSION() AS version, @@port AS port, DATABASE() AS database_name')->fetch();
    $tables = [];
    foreach (['topics', 'vocabularies', 'questions', 'admin_users'] as $table) {
        $tables[$table] = (int) $db->query("SELECT COUNT(*) FROM `$table`")->fetchColumn();
    }
    $details = [];
    if (in_array('--cefr', $argv, true)) {
        foreach (['vocabularies', 'questions'] as $table) {
            $details[$table . '_levels'] = $db->query("SELECT cefr_level, COUNT(*) AS count FROM `$table` GROUP BY cefr_level ORDER BY cefr_level")->fetchAll();
        }
    }
    if (in_array('--schema', $argv, true)) {
        foreach (['topics', 'vocabularies', 'questions'] as $table) {
            $details[$table] = $db->query("SHOW CREATE TABLE `$table`")->fetch()['Create Table'];
        }
        $details['question_types'] = $db->query('SELECT type, COUNT(*) AS count FROM questions GROUP BY type')->fetchAll();
        $details['vocabulary_types'] = $db->query('SELECT type, COUNT(*) AS count FROM vocabularies GROUP BY type')->fetchAll();
    }
    echo json_encode(['connected' => true, 'server' => $server, 'rows' => $tables, 'details' => $details], JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE) . PHP_EOL;
} catch (Throwable $e) {
    fwrite(STDERR, 'Database check failed: ' . $e->getMessage() . PHP_EOL);
    exit(1);
}
