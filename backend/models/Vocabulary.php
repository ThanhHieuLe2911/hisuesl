<?php
require_once __DIR__ . '/../services/ContentRules.php';

class Vocabulary {
    private PDO $db;

    public function __construct(PDO $db) {
        $this->db = $db;
    }

    public function getByUnit(int $unitId, ?string $level = null): array {
        $stmt = $this->db->prepare(
            'SELECT * FROM vocabularies WHERE unit_id = ?' . ($level === null ? '' : ' AND cefr_level = ?') . ' ORDER BY id ASC'
        );
        $stmt->execute($level === null ? [$unitId] : [$unitId, $level]);
        return $stmt->fetchAll(PDO::FETCH_ASSOC);
    }

    public function getByIds(array $ids): array {
        $clean = [];
        foreach ($ids as $raw) {
            $raw = trim((string) $raw);
            if ($raw === '') continue;
            $clean[] = ContentRules::contentId($raw);
            if (count($clean) >= 200) break;
        }
        $clean = array_values(array_unique($clean));
        if (empty($clean)) return [];
        $placeholders = implode(',', array_fill(0, count($clean), '?'));
        $stmt = $this->db->prepare("SELECT * FROM vocabularies WHERE id IN ($placeholders) ORDER BY unit_id ASC, id ASC");
        $stmt->execute($clean);
        return $stmt->fetchAll(PDO::FETCH_ASSOC);
    }

    public function getById(string $id): ?array {
        $stmt = $this->db->prepare("SELECT * FROM vocabularies WHERE id = ?");
        $stmt->execute([$id]);
        $result = $stmt->fetch(PDO::FETCH_ASSOC);
        return $result ?: null;
    }
}
