<?php
require_once __DIR__ . '/../services/ContentRules.php';
class Question {
    private PDO $db;
    public function __construct(PDO $db) { $this->db = $db; }
    public function getByUnit(int $unitId, ?string $level = null): array {
        $stmt = $this->db->prepare('SELECT * FROM questions WHERE unit_id = ?' . ($level === null ? '' : ' AND cefr_level = ?') . ' ORDER BY id ASC');
        $stmt->execute($level === null ? [$unitId] : [$unitId, $level]);
        return array_map([ContentRules::class, 'questionForApi'], $stmt->fetchAll());
    }
    public function getById(string $id): ?array {
        $stmt = $this->db->prepare('SELECT * FROM questions WHERE id = ?');
        $stmt->execute([$id]);
        $row = $stmt->fetch();
        return $row ? ContentRules::questionForApi($row) : null;
    }
}
