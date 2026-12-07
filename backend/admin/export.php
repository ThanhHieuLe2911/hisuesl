<?php
require_once __DIR__ . '/includes/bootstrap.php';
require_once __DIR__ . '/../services/ContentCsv.php';
$type = $_GET['type'] ?? null;
if ($type !== null && (!is_string($type) || !isset(ContentCsv::COLUMNS[$type]))) {
    http_response_code(400); exit('Loại dữ liệu không hợp lệ.');
}
$tables = $type === null ? array_keys(ContentCsv::COLUMNS) : [$type];
$levelFilter = queryText('level');
if ($levelFilter !== '') {
    try { $levelFilter = ContentRules::cefrLevel($levelFilter); }
    catch (InvalidArgumentException $e) { http_response_code(400); exit(htmlspecialchars($e->getMessage())); }
}
// Read a consistent snapshot before sending the download headers.
$db->beginTransaction();
$export = [];
try {
    foreach ($tables as $table) {
        $filtered = $levelFilter !== '' && $table !== 'topics';
        $stmt = $db->prepare("SELECT * FROM `$table`" . ($filtered ? ' WHERE cefr_level = ?' : '') . ' ORDER BY id');
        $stmt->execute($filtered ? [$levelFilter] : []);
        $export[$table] = $stmt->fetchAll();
    }
    $db->commit();
} catch (Throwable $e) {
    if ($db->inTransaction()) $db->rollBack();
    throw $e;
}
header('Content-Type: text/csv; charset=utf-8');
header('Content-Disposition: attachment; filename="hisuesl_export_' . date('Ymd_His') . '.csv"');
$stream = fopen('php://output', 'w');
fwrite($stream, "\xEF\xBB\xBF");
foreach ($export as $table => $rows) ContentCsv::write($stream, $table, $rows, $type === null);
fclose($stream);
