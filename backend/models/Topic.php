<?php
class Topic {
    public function __construct(private PDO $db) {}
    private function select(?int $id, ?string $level): array {
        $params = [];
        $filter = '';
        if ($level !== null) { $filter = ' AND cefr_level = ?'; $params = [$level, $level]; }
        $sql = "SELECT t.*,
            (SELECT COUNT(*) FROM vocabularies WHERE unit_id = t.id $filter) AS vocabulary_count,
            (SELECT COUNT(*) FROM questions WHERE unit_id = t.id $filter) AS question_count FROM topics t";
        if ($id !== null) { $sql .= ' WHERE t.id = ?'; $params[] = $id; }
        $stmt = $this->db->prepare($sql . ' ORDER BY t.id');
        $stmt->execute($params);
        return array_map(static function ($row) use ($level) {
            $row['cefr_level'] = $level;
            return $row;
        }, $stmt->fetchAll());
    }
    public function getAll(?string $level = null): array { return $this->select(null, $level); }
    public function getById(int $id, ?string $level = null): ?array { return $this->select($id, $level)[0] ?? null; }
}
