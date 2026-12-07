<?php
require_once __DIR__ . '/CefrDataset.php';
require_once __DIR__ . '/ContentService.php';

final class CefrMigration {
    public function __construct(private PDO $db) {}

    public function plan(): array {
        $audit = json_decode(file_get_contents(__DIR__ . '/../data/cefr_legacy_audit.json'), true, 512, JSON_THROW_ON_ERROR);
        $seed = CefrDataset::load();
        $plan = ['schema_tables' => [], 'classify' => [], 'insert' => [], 'issues' => [], 'coverage' => []];
        $topics = $this->db->query('SELECT id, title FROM topics')->fetchAll(PDO::FETCH_KEY_PAIR);
        foreach ($audit['topics'] as $id => $title) {
            if (($topics[$id] ?? null) !== $title) $plan['issues'][] = "Topic $id differs from the reviewed curriculum; no automatic import.";
        }
        foreach (['vocabularies', 'questions'] as $table) {
            $hasLevel = (bool) $this->db->query("SHOW COLUMNS FROM `$table` LIKE 'cefr_level'")->fetch();
            if (!$hasLevel) $plan['schema_tables'][] = $table;
            $existing = $this->db->query("SELECT * FROM `$table`")->fetchAll();
            $ids = []; $wordKeys = [];
            $plan['classify'][$table] = []; $plan['insert'][$table] = [];
            foreach ($existing as $row) {
                $ids[$row['id']] = true;
                $level = $row['cefr_level'] ?? null;
                if (!$hasLevel) {
                    $review = $audit[$table][$row['id']] ?? null;
                    if ($review === null) {
                        $plan['issues'][] = "$table/{$row['id']} was not present in the reviewed snapshot.";
                    } else {
                        foreach ($review['expected'] as $key => $value) {
                            $json = $table === 'questions' && ($key === 'options' || ($key === 'correct_answer' && $row['type'] === 'arrange'));
                            $matches = $json ? json_decode($row[$key] ?? 'null', true) === json_decode($value ?? 'null', true) : (string) $row[$key] === (string) $value;
                            if (!$matches) $plan['issues'][] = "$table/{$row['id']}/$key changed since review.";
                        }
                        $level = $review['cefr_level'];
                        $plan['classify'][$table][$row['id']] = $level;
                    }
                }
                if ($level !== null) $plan['coverage'][$row['unit_id']][$level][$table] = ($plan['coverage'][$row['unit_id']][$level][$table] ?? 0) + 1;
                if ($table === 'vocabularies' && $level !== null) $wordKeys[$this->wordKey($row, $level)] = true;
            }
            foreach ($seed[$table] as $row) {
                if (isset($ids[$row['id']])) continue; // Do not overwrite Admin edits.
                if ($table === 'vocabularies' && isset($wordKeys[$this->wordKey($row, $row['cefr_level'])])) continue;
                $plan['insert'][$table][] = $row;
                $plan['coverage'][$row['unit_id']][$row['cefr_level']][$table] = ($plan['coverage'][$row['unit_id']][$row['cefr_level']][$table] ?? 0) + 1;
            }
        }
        return $plan;
    }

    private function wordKey(array $row, string $level): string {
        return $row['unit_id'] . '|' . $level . '|' . mb_strtolower(trim($row['word'])) . '|' . $row['type'];
    }

    public function apply(string $backupDirectory): array {
        // Serialize multiple runs. MySQL DDL commits implicitly, so schema changes
        // are additive and resumable; the data import itself is one transaction.
        if ((int) $this->db->query("SELECT GET_LOCK(CONCAT(DATABASE(), ':cefr'), 5)")->fetchColumn() !== 1) throw new RuntimeException('Another CEFR migration is running.');
        try {
            $plan = $this->plan();
            if ($plan['issues']) throw new RuntimeException(implode("\n", $plan['issues']));
            if (!$plan['schema_tables'] && !$plan['insert']['vocabularies'] && !$plan['insert']['questions']) return ['changed' => false];
            if (!is_dir($backupDirectory) && !mkdir($backupDirectory, 0770, true)) throw new RuntimeException('Cannot create backup directory.');
            $backup = ['database' => $this->db->query('SELECT DATABASE()')->fetchColumn(), 'schema' => [], 'rows' => []];
            foreach (['topics','vocabularies','questions'] as $table) {
                $backup['schema'][$table] = $this->db->query("SHOW CREATE TABLE `$table`")->fetch()['Create Table'];
                $backup['rows'][$table] = $this->db->query("SELECT * FROM `$table`")->fetchAll();
            }
            $path = $backupDirectory . '/cefr_' . date('Ymd_His') . '_' . bin2hex(random_bytes(4)) . '.json';
            $bytes = json_encode($backup, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT | JSON_THROW_ON_ERROR);
            if (file_put_contents($path, $bytes, LOCK_EX) !== strlen($bytes)) throw new RuntimeException('Backup incomplete; no data changed.');
            // A journal records the reviewed classification before the first DDL.
            $journal = $backupDirectory . '/cefr_pending_' . $backup['database'] . '.json';
            if (!is_file($journal) && file_put_contents($journal, json_encode($plan['classify'], JSON_THROW_ON_ERROR), LOCK_EX) === false) throw new RuntimeException('Cannot write migration journal.');
            $classify = json_decode(file_get_contents($journal), true, 512, JSON_THROW_ON_ERROR);
            $this->db->exec('CREATE TABLE IF NOT EXISTS cefr_levels (code VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY, sort_order TINYINT NOT NULL UNIQUE) ENGINE=InnoDB');
            $this->db->exec("INSERT IGNORE INTO cefr_levels VALUES ('A1',1),('A2',2),('B1',3),('B2',4)");
            foreach ($plan['schema_tables'] as $table) {
                $this->db->exec("ALTER TABLE `$table` ADD COLUMN cefr_level VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin NULL,
                    ADD INDEX idx_cefr_unit (cefr_level, unit_id), ADD FOREIGN KEY (cefr_level) REFERENCES cefr_levels(code)");
            }
            $this->db->beginTransaction();
            try {
                foreach ($classify as $table => $rows) {
                    if (!in_array($table, ['vocabularies','questions'], true)) throw new RuntimeException('Invalid migration journal.');
                    $stmt = $this->db->prepare("UPDATE `$table` SET cefr_level = ? WHERE id = ? AND cefr_level IS NULL");
                    foreach ($rows as $id => $level) $stmt->execute([$level, $id]);
                }
                // Replan after classification; no duplicates if resuming after DDL.
                $after = $this->plan();
                $content = new ContentService($this->db);
                foreach ($after['insert'] as $table => $rows) foreach ($rows as $row) $content->save($table, $row, null, $row['id']);
                $this->db->commit();
            } catch (Throwable $e) { if ($this->db->inTransaction()) $this->db->rollBack(); throw $e; }
            unlink($journal);
            return ['changed' => true, 'backup' => $path, 'inserted' => array_map('count', $after['insert']), 'classified' => array_map('count', $classify)];
        } finally { $this->db->query("SELECT RELEASE_LOCK(CONCAT(DATABASE(), ':cefr'))"); }
    }
}
