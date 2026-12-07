<?php
require_once __DIR__ . '/ContentRules.php';

final class ContentService {
    private PDO $db;
    public function __construct(PDO $db) { $this->db = $db; }

    public function find(string $table, $id): ?array {
        $this->checkTable($table);
        $stmt = $this->db->prepare("SELECT * FROM `$table` WHERE id = ?");
        $stmt->execute([$id]);
        return $stmt->fetch() ?: null;
    }

    private function checkTable(string $table): void {
        if (!in_array($table, ['topics', 'vocabularies', 'questions'], true)) throw new InvalidArgumentException('Loại dữ liệu không hợp lệ.');
    }

    public function save(string $table, array $input, $id = null, $importId = null) {
        $this->checkTable($table);
        $data = $table === 'topics' ? ContentRules::topic($input)
            : ($table === 'vocabularies' ? ContentRules::vocabulary($input) : ContentRules::question($input));
        if ($id !== null) $id = $table === 'topics' ? ContentRules::positiveId($id) : ContentRules::contentId($id);
        if ($importId !== null) $importId = $table === 'topics' ? ContentRules::positiveId($importId) : ContentRules::contentId($importId);
        $ownTransaction = !$this->db->inTransaction();
        if ($ownTransaction) $this->db->beginTransaction();
        try {
            if ($table !== 'topics') {
                // Lock the parent to serialize child writes against topic deletion.
                $parent = $this->db->prepare('SELECT id FROM topics WHERE id = ? FOR UPDATE');
                $parent->execute([$data['unit_id']]);
                if (!$parent->fetch()) throw new InvalidArgumentException('Chủ đề không tồn tại.');
            }
            if ($id !== null) {
                $existing = $this->db->prepare("SELECT id FROM `$table` WHERE id = ? FOR UPDATE");
                $existing->execute([$id]);
                if (!$existing->fetch()) throw new InvalidArgumentException('Bản ghi không tồn tại hoặc đã bị xóa.');
                $fields = implode(', ', array_map(static fn($f) => "`$f` = ?", array_keys($data)));
                $this->db->prepare("UPDATE `$table` SET $fields WHERE id = ?")->execute([...array_values($data), $id]);
            } else {
                // Opaque stable IDs fit varchar(20); deletions or moving units cannot reuse them.
                if ($importId !== null) $data = ['id' => $importId] + $data;
                elseif ($table !== 'topics') $data = ['id' => ($table === 'questions' ? 'q' : 'v') . bin2hex(random_bytes(8))] + $data;
                $columns = '`' . implode('`, `', array_keys($data)) . '`';
                $placeholders = implode(', ', array_fill(0, count($data), '?'));
                $this->db->prepare("INSERT INTO `$table` ($columns) VALUES ($placeholders)")->execute(array_values($data));
                $id = $data['id'] ?? (int) $this->db->lastInsertId();
            }
            if ($ownTransaction) $this->db->commit();
            return $id;
        } catch (Throwable $e) {
            if ($ownTransaction && $this->db->inTransaction()) $this->db->rollBack();
            throw $e;
        }
    }

    public function delete(string $table, $id): void {
        $this->checkTable($table);
        $id = $table === 'topics' ? ContentRules::positiveId($id) : ContentRules::contentId($id);
        $ownTransaction = !$this->db->inTransaction();
        if ($ownTransaction) $this->db->beginTransaction();
        try {
            $stmt = $this->db->prepare("SELECT id FROM `$table` WHERE id = ? FOR UPDATE");
            $stmt->execute([$id]);
            if (!$stmt->fetch()) throw new InvalidArgumentException('Bản ghi không tồn tại hoặc đã bị xóa.');
            if ($table === 'topics') {
                foreach (['vocabularies', 'questions'] as $child) {
                    $stmt = $this->db->prepare("SELECT id FROM `$child` WHERE unit_id = ? LIMIT 1 FOR UPDATE");
                    $stmt->execute([$id]);
                    if ($stmt->fetch()) throw new InvalidArgumentException('Không thể xóa chủ đề còn từ vựng hoặc câu hỏi. Hãy chuyển hoặc xóa học liệu liên quan trước.');
                }
            }
            $this->db->prepare("DELETE FROM `$table` WHERE id = ?")->execute([$id]);
            if ($ownTransaction) $this->db->commit();
        } catch (Throwable $e) {
            if ($ownTransaction && $this->db->inTransaction()) $this->db->rollBack();
            throw $e;
        }
    }
}
