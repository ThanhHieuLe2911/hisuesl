<?php
class Topic {
    public function __construct(private PDO $db) {}
    private function select(?int $id, ?string $level, bool $includeVocab = false): array {
        $params = [];
        $filter = '';
        if ($level !== null) { $filter = ' AND cefr_level = ?'; $params = [$level, $level]; }
        $sql = "SELECT t.*,
            (SELECT COUNT(*) FROM vocabularies WHERE unit_id = t.id $filter) AS vocabulary_count,
            (SELECT COUNT(*) FROM questions WHERE unit_id = t.id $filter) AS question_count FROM topics t";
        if ($id !== null) { $sql .= ' WHERE t.id = ?'; $params[] = $id; }
        $stmt = $this->db->prepare($sql . ' ORDER BY t.id');
        $stmt->execute($params);
        $topics = $stmt->fetchAll();

        $vocabsByUnit = [];
        if ($includeVocab && !empty($topics)) {
            $vWhere = ['cefr_level IS NOT NULL'];
            $vParams = [];
            if ($level !== null) {
                $vWhere = ['cefr_level = ?'];
                $vParams[] = $level;
            }
            if ($id !== null) {
                $vWhere[] = 'unit_id = ?';
                $vParams[] = $id;
            }
            $vStmt = $this->db->prepare('SELECT * FROM vocabularies WHERE ' . implode(' AND ', $vWhere) . ' ORDER BY unit_id ASC, id ASC');
            $vStmt->execute($vParams);
            foreach ($vStmt->fetchAll() as $v) {
                $vocabsByUnit[(int) $v['unit_id']][] = $v;
            }
        }

        return array_map(static function ($row) use ($level, $includeVocab, $vocabsByUnit) {
            $row['cefr_level'] = $level;
            if ($includeVocab) {
                $row['vocabularies'] = $vocabsByUnit[(int) $row['id']] ?? [];
            }
            return $row;
        }, $topics);
    }
    public function getAll(?string $level = null, bool $includeVocab = false): array { return $this->select(null, $level, $includeVocab); }
    public function getById(int $id, ?string $level = null, bool $includeVocab = false): ?array { return $this->select($id, $level, $includeVocab)[0] ?? null; }
}
