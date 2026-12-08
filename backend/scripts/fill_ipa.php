<?php
// Applies verified Oxford IPA pronunciations from backend/data/cefr_ipa.json to vocabularies missing pronunciation.
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/../config/environment.php';

$db = connectDatabase();
$ipaFile = __DIR__ . '/../data/cefr_ipa.json';
if (!is_file($ipaFile)) {
    fwrite(STDERR, "Missing backend/data/cefr_ipa.json\n");
    exit(1);
}
$map = json_decode(file_get_contents($ipaFile), true, 512, JSON_THROW_ON_ERROR);
if (!is_array($map)) {
    fwrite(STDERR, "Invalid cefr_ipa.json\n");
    exit(1);
}

$db->beginTransaction();
try {
    $stmt = $db->prepare("UPDATE vocabularies SET pronunciation = ? WHERE id = ? AND (pronunciation IS NULL OR TRIM(pronunciation) = '')");
    $updated = 0;
    foreach ($map as $id => $ipa) {
        $ipa = trim((string) $ipa);
        if ($ipa === '' || !str_starts_with($ipa, '/') || !str_ends_with($ipa, '/') || mb_strlen($ipa) > 100) {
            throw new RuntimeException("Invalid IPA format for $id: $ipa");
        }
        $stmt->execute([$ipa, (string) $id]);
        $updated += $stmt->rowCount();
    }
    $db->commit();

    $remaining = (int) $db->query("SELECT COUNT(*) FROM vocabularies WHERE pronunciation IS NULL OR TRIM(pronunciation) = ''")->fetchColumn();
    $sample = $db->query("SELECT id, word, pronunciation, type FROM vocabularies WHERE unit_id = 1 AND cefr_level = 'A1' ORDER BY id ASC LIMIT 10")->fetchAll();
    echo json_encode([
        'updated' => $updated,
        'remaining_missing_ipa' => $remaining,
        'sample_unit1_A1' => $sample,
    ], JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE) . "\n";
} catch (Throwable $e) {
    if ($db->inTransaction()) $db->rollBack();
    fwrite(STDERR, 'fill_ipa failed: ' . $e->getMessage() . "\n");
    exit(1);
}
