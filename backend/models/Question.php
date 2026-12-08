<?php
require_once __DIR__ . '/../services/ContentRules.php';
class Question {
    private PDO $db;
    public function __construct(PDO $db) { $this->db = $db; }

    public function getByUnit(int $unitId, ?string $level = null, bool $publicMode = false): array {
        if ($level === null) {
            $sql = $publicMode
                ? 'SELECT * FROM questions WHERE unit_id = ? AND cefr_level IS NOT NULL ORDER BY id ASC'
                : 'SELECT * FROM questions WHERE unit_id = ? ORDER BY id ASC';
            $params = [$unitId];
        } else {
            $sql = 'SELECT * FROM questions WHERE unit_id = ? AND cefr_level = ? ORDER BY id ASC';
            $params = [$unitId, $level];
        }
        $stmt = $this->db->prepare($sql);
        $stmt->execute($params);
        $mapper = $publicMode ? [ContentRules::class, 'questionForPublicApi'] : [ContentRules::class, 'questionForApi'];
        return array_map($mapper, $stmt->fetchAll());
    }

    public function getById(string $id): ?array {
        $stmt = $this->db->prepare('SELECT * FROM questions WHERE id = ?');
        $stmt->execute([$id]);
        $row = $stmt->fetch();
        return $row ? ContentRules::questionForApi($row) : null;
    }
}
