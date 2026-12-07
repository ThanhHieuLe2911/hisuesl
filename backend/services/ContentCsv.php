<?php
require_once __DIR__ . '/ContentService.php';

final class ContentCsv {
    public const COLUMNS = [
        'topics' => ['id', 'title', 'description', 'image_path', 'color'],
        'vocabularies' => ['id', 'unit_id', 'word', 'meaning', 'pronunciation', 'type', 'example_sentence', 'cefr_level'],
        'questions' => ['id', 'unit_id', 'type', 'question_text', 'correct_answer', 'options', 'cefr_level'],
    ];

    public static function parse(string $csv, string $selected): array {
        if (!isset(self::COLUMNS[$selected])) throw new InvalidArgumentException('Loại dữ liệu CSV không hợp lệ.');
        if (strlen($csv) > 5 * 1024 * 1024) throw new InvalidArgumentException('CSV vượt quá 5MB.');
        $stream = fopen('php://temp', 'r+');
        fwrite($stream, preg_replace('/^\xEF\xBB\xBF/', '', $csv));
        rewind($stream);
        $section = $selected;
        $headers = null;
        $records = [];
        $number = 0;
        try {
            while (($cells = fgetcsv($stream, 0, ',', '"', '')) !== false) {
                $number++;
                if (count($cells) === 1 && trim($cells[0] ?? '') === '') continue;
                if (count($cells) === 1 && preg_match('/^=== (TOPICS|VOCABULARIES|QUESTIONS) ===$/', trim($cells[0]), $match)) {
                    $section = strtolower($match[1]);
                    $headers = null;
                    continue;
                }
                if ($section !== $selected) continue;
                if ($headers === null) {
                    $headers = array_map('trim', $cells);
                    if ($headers !== self::COLUMNS[$selected]) {
                        throw new InvalidArgumentException('Header CSV phải là: ' . implode(',', self::COLUMNS[$selected]));
                    }
                    continue;
                }
                if (count($cells) !== count($headers)) throw new InvalidArgumentException("Bản ghi CSV $number sai số cột.");
                $records[] = array_combine($headers, $cells);
                if (count($records) > 10000) throw new InvalidArgumentException('CSV vượt quá 10000 bản ghi.');
            }
        } finally { fclose($stream); }
        if (!$records) throw new InvalidArgumentException('Không có bản ghi phù hợp trong CSV.');
        return $records;
    }

    public static function import(PDO $db, string $selected, array $records): array {
        $content = new ContentService($db);
        $inserted = 0;
        $skipped = 0;
        $db->beginTransaction();
        try {
            foreach ($records as $index => $row) {
                try {
                    if ($selected !== 'topics') ContentRules::contentLevel($row);
                    $id = $selected === 'topics' ? ContentRules::positiveId($row['id'] ?? '') : ContentRules::contentId($row['id'] ?? '');
                    // Keep existing content and all stable IDs; never cast string IDs to integers.
                    if ($content->find($selected, $id)) { $skipped++; continue; }
                    $content->save($selected, $row, null, $id);
                    $inserted++;
                } catch (InvalidArgumentException | PDOException $e) {
                    throw new InvalidArgumentException('Bản ghi ' . ($index + 1) . ': dữ liệu không hợp lệ hoặc ID bị trùng. ' . ($e instanceof InvalidArgumentException ? $e->getMessage() : ''), 0, $e);
                }
            }
            $db->commit();
        } catch (Throwable $e) {
            if ($db->inTransaction()) $db->rollBack();
            throw $e;
        }
        return ['inserted' => $inserted, 'skipped' => $skipped, 'errors' => []];
    }

    public static function write($stream, string $table, array $rows, bool $section = true): void {
        if (!isset(self::COLUMNS[$table])) throw new InvalidArgumentException('Loại dữ liệu CSV không hợp lệ.');
        if ($section) fputcsv($stream, ['=== ' . strtoupper($table) . ' ==='], ',', '"', '');
        fputcsv($stream, self::COLUMNS[$table], ',', '"', '');
        foreach ($rows as $row) {
            fputcsv($stream, array_map(static fn($column) => $column === 'cefr_level' ? ($row[$column] ?? 'unclassified') : ($row[$column] ?? ''), self::COLUMNS[$table]), ',', '"', '');
        }
    }
}
