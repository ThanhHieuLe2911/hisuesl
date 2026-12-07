<?php
// Additive/idempotent repair: preserves every existing content ID and row.
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/../config/environment.php';
require_once __DIR__ . '/../services/ContentRules.php';
$db = connectDatabase();
$rows = [];
foreach (['topics', 'vocabularies', 'questions'] as $table) {
    $rows[$table] = $db->query("SELECT * FROM `$table` ORDER BY id")->fetchAll();
}
$updates = [];
$issues = [];
foreach ($rows['questions'] as $row) {
    try {
        ContentRules::contentId($row['id']);
        // This repair can also run before the additive CEFR migration.
        $normalized = ContentRules::question($row + ['cefr_level' => null]);
        $answerMatches = $normalized['type'] === 'arrange'
            ? json_decode($row['correct_answer'], true) === json_decode($normalized['correct_answer'], true)
            : $row['correct_answer'] === $normalized['correct_answer'];
        if ($row['type'] !== $normalized['type'] || !$answerMatches
            || json_decode($row['options'] ?? 'null', true) !== json_decode($normalized['options'] ?? 'null', true)) $updates[$row['id']] = $normalized;
    } catch (InvalidArgumentException $e) { $issues[] = 'Question ' . $row['id'] . ': ' . $e->getMessage(); }
}
$column = $db->query("SHOW COLUMNS FROM topics WHERE Field = 'id'")->fetch();
$needsAutoIncrement = strpos($column['Extra'], 'auto_increment') === false;
echo json_encode(['topic_auto_increment_needed' => $needsAutoIncrement,
    'question_rows_to_normalize' => count($updates), 'issues' => $issues], JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE) . PHP_EOL;
if ($issues) exit(1);
if (!in_array('--apply', $argv, true)) { echo "Dry run. Use --apply to repair.\n"; exit; }
if (!$needsAutoIncrement && !$updates) { echo "Already up to date.\n"; exit; }
$directory = __DIR__ . '/../storage/backups';
if (!is_dir($directory) && !mkdir($directory, 0770, true)) throw new RuntimeException('Cannot create backup directory.');
$backup = $directory . '/content_' . date('Ymd_His') . '_' . bin2hex(random_bytes(4)) . '.json';
if (file_put_contents($backup, json_encode($rows, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR)) === false) throw new RuntimeException('Backup failed; migration cancelled.');
if ($needsAutoIncrement) {
    // Only the AUTO_INCREMENT attribute changes; the column type and foreign keys stay intact.
    $db->exec('SET FOREIGN_KEY_CHECKS = 0');
    try { $db->exec('ALTER TABLE topics MODIFY id INT NOT NULL AUTO_INCREMENT'); }
    finally { $db->exec('SET FOREIGN_KEY_CHECKS = 1'); }
}
$db->beginTransaction();
try {
    $stmt = $db->prepare('UPDATE questions SET type = ?, correct_answer = ?, options = ? WHERE id = ?');
    foreach ($updates as $id => $data) $stmt->execute([$data['type'], $data['correct_answer'], $data['options'], $id]);
    $db->commit();
} catch (Throwable $e) { $db->rollBack(); throw $e; }
echo 'Migration complete. Backup: ' . $backup . PHP_EOL;
