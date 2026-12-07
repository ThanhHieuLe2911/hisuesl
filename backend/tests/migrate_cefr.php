<?php
if (PHP_SAPI !== 'cli') exit;
require_once __DIR__ . '/../config/environment.php';
require_once __DIR__ . '/../services/CefrMigration.php';
$server = connectDatabase();
$name = 'hisuesl_test_' . bin2hex(random_bytes(6));
$directory = __DIR__ . '/../storage/' . $name;
$created = false; $checks = 0;
function verify(bool $ok, string $message): void {
    global $checks;
    if (!$ok) throw new RuntimeException('FAIL: ' . $message);
    $checks++;
}
try {
    $server->exec("CREATE DATABASE `$name` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"); $created = true;
    $db = connectDatabase($name);
    $schema = file_get_contents(__DIR__ . '/../sql/content_schema.sql');
    // Simulate the old schema, rather than only testing an already migrated DB.
    $schema = preg_replace('/^.*(?:cefr_level VARCHAR|idx_vocab_level_unit|idx_question_level_unit|FOREIGN KEY \(cefr_level\)).*\R/m', '', $schema);
    foreach (explode(';', $schema) as $sql) if (trim($sql) !== '') $db->exec($sql);
    $audit = json_decode(file_get_contents(__DIR__ . '/../data/cefr_legacy_audit.json'), true, 512, JSON_THROW_ON_ERROR);
    $stmt = $db->prepare("INSERT INTO topics(id,title,image_path,color) VALUES (?,?,'assets/icons/handshake.png','#4CB050')");
    foreach ($audit['topics'] as $id => $title) $stmt->execute([$id,$title]);
    foreach (['vocabularies','questions'] as $table) foreach ($audit[$table] as $id => $review) {
        $row = ['id' => $id] + $review['expected'];
        $columns = '`' . implode('`,`', array_keys($row)) . '`';
        $marks = implode(',', array_fill(0,count($row),'?'));
        $db->prepare("INSERT INTO `$table` ($columns) VALUES ($marks)")->execute(array_values($row));
    }
    $migration = new CefrMigration($db);
    $plan = $migration->plan();
    verify(!$plan['issues'] && count($plan['schema_tables']) === 2, 'old schema planned: ' . json_encode(array_slice($plan['issues'],0,3)));
    $db->exec("UPDATE vocabularies SET meaning='Changed by admin' WHERE id='v1_1'");
    verify(count($migration->plan()['issues']) > 0, 'refuse changed review snapshot');
    $db->prepare('UPDATE vocabularies SET meaning=? WHERE id=?')->execute([$audit['vocabularies']['v1_1']['expected']['meaning'],'v1_1']);
    $result = $migration->apply($directory);
    verify($result['changed'] && is_file($result['backup']), 'backup made before mutation');
    $backup = json_decode(file_get_contents($result['backup']), true, 512, JSON_THROW_ON_ERROR);
    verify(count($backup['rows']['vocabularies']) === 120 && count($backup['rows']['questions']) === 80, 'backup contains all legacy rows');
    foreach (['vocabularies','questions'] as $table) {
        foreach ($audit[$table] as $id => $review) {
            $stmt = $db->prepare("SELECT * FROM `$table` WHERE id=?"); $stmt->execute([$id]); $row = $stmt->fetch();
            verify($row && $row['cefr_level'] === $review['cefr_level'], 'legacy ID and reviewed classification preserved');
            foreach ($review['expected'] as $key => $value) {
                $json = $table === 'questions' && ($key === 'options' || ($key === 'correct_answer' && $row['type'] === 'arrange'));
                verify($json ? json_decode($row[$key] ?? 'null', true) === json_decode($value ?? 'null', true) : (string)$row[$key] === (string)$value, 'legacy content preserved');
            }
        }
        $coverage = $db->query("SELECT unit_id,cefr_level,COUNT(*) AS n FROM `$table` WHERE cefr_level IS NOT NULL GROUP BY unit_id,cefr_level")->fetchAll();
        verify(count($coverage) === 32, 'all topic-level combinations exist');
        foreach ($coverage as $row) verify($row['n'] >= ($table === 'questions' ? 10 : 15), 'minimum reviewed coverage');
    }
    verify((int)$db->query('SELECT COUNT(*) FROM vocabularies WHERE cefr_level IS NULL')->fetchColumn() === 34, 'unverified/C1 words are retained but excluded');
    $again = $migration->apply($directory);
    verify(!$again['changed'], 'second run is idempotent');
    $id = $db->query("SELECT id FROM vocabularies WHERE id LIKE 'cv%' LIMIT 1")->fetchColumn();
    $db->prepare('UPDATE vocabularies SET meaning=? WHERE id=?')->execute(['Admin changed this', $id]);
    verify(!$migration->apply($directory)['changed'], 'seed never overwrites admin edits');
    $stmt = $db->prepare('SELECT meaning FROM vocabularies WHERE id=?'); $stmt->execute([$id]);
    verify($stmt->fetchColumn() === 'Admin changed this', 'admin edits remain intact');
    echo "PASS: $checks migration checks (legacy preservation, backup, all levels, idempotence).\n";
} finally {
    if ($created && preg_match('/^hisuesl_test_[a-f0-9]{12}$/', $name)) $server->exec("DROP DATABASE `$name`");
    if (is_dir($directory)) {
        foreach (glob($directory . '/*') as $file) if (is_file($file)) unlink($file);
        rmdir($directory);
    }
}
