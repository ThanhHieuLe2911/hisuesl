<?php
// Backup-first, transactional curriculum normalizer:
// 1. Classifies all remaining NULL CEFR vocabularies (34) and questions (24) per Oxford / Cambridge CEFR.
// 2. Reclassifies obscure 'interj' POS tags to clear 'phrase'.
// 3. Standardizes all IDs to deterministic, ordered format:
//      vocabularies -> v{unit_id}_{cefr_level}_{01..NN}
//      questions    -> q{unit_id}_{cefr_level}_{01..NN}
// 4. Seeds id_sequences so future Admin inserts continue sequentially without reusing deleted IDs.

if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }

require_once __DIR__ . '/../config/environment.php';
require_once __DIR__ . '/migrate_level1.php';

$db = connectDatabase();
Level1Migration::apply($db);

// 1. Full JSON backup before any changes
$backupDir = __DIR__ . '/../storage/backups';
if (!is_dir($backupDir)) mkdir($backupDir, 0770, true);
$backup = [
    'database' => $db->query('SELECT DATABASE()')->fetchColumn(),
    'created_at' => date('c'),
    'topics' => $db->query('SELECT * FROM topics ORDER BY id')->fetchAll(),
    'vocabularies' => $db->query('SELECT * FROM vocabularies ORDER BY unit_id, id')->fetchAll(),
    'questions' => $db->query('SELECT * FROM questions ORDER BY unit_id, id')->fetchAll(),
];
$backupPath = $backupDir . '/normalize_curriculum_' . date('Ymd_His') . '.json';
file_put_contents($backupPath, json_encode($backup, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT), LOCK_EX);

// Oxford / Cambridge EVP classification for previously NULL legacy items
$vocabLevels = [
    // Unit 1: Chào hỏi
    'v1_2'  => 'A2', // Surname (Cambridge A2 KET)
    'v1_3'  => 'A1', // Nationality (Oxford/Cambridge A1)
    'v1_7'  => 'B1', // Nickname (Cambridge B1 PET)
    'v1_10' => 'A2', // Hometown (Cambridge A2)
    'v1_11' => 'B1', // Shake hands (Cambridge B1 PET)
    'v1_15' => 'A1', // See you later (Cambridge A1)
    // Unit 2: Thời tiết
    'v2_2'  => 'B1', // Humid (Cambridge B1 PET)
    'v2_4'  => 'B1', // Stormy (Cambridge B1)
    'v2_6'  => 'A2', // Foggy (Cambridge A2 KET)
    'v2_7'  => 'B1', // Lightning (Cambridge B1 PET)
    'v2_12' => 'A2', // Raincoat (Cambridge A2 KET)
    'v2_14' => 'B1', // Freezing (Cambridge B1 PET)
    // Unit 3: Thời gian
    'v3_8'  => 'A2', // Calendar (Cambridge A2 KET)
    'v3_12' => 'B2', // Punctual (Cambridge B2 FCE)
    'v3_13' => 'B2', // Dawn (Cambridge B2 FCE)
    'v3_14' => 'B2', // Dusk (Cambridge B2)
    // Unit 4: Mua sắm
    'v4_1'  => 'B1', // Bargain (verb, Cambridge B1 PET)
    'v4_5'  => 'B1', // Fitting room (Cambridge B1 PET)
    'v4_6'  => 'B1', // Cashier (Cambridge B1)
    'v4_10' => 'A2', // Wallet (Cambridge A2 KET)
    'v4_11' => 'A2', // Credit card (Cambridge A2 KET)
    // Unit 5: Thể thao
    'v5_6'  => 'B1', // Gymnasium (Cambridge B1)
    'v5_14' => 'B1', // Jogging (Cambridge B1 PET)
    // Unit 7: Hoạt động thường ngày
    'v7_2'  => 'B2', // Commute (Cambridge B2 FCE)
    'v7_5'  => 'B1', // Housework (Cambridge B1 PET)
    'v7_6'  => 'B1', // Laundry (Cambridge B1 PET)
    'v7_10' => 'A1', // Wake up (Cambridge A1)
    'v7_12' => 'B2', // Nap (Cambridge B2)
    'v7_14' => 'A1', // Shower (Oxford/Cambridge A1)
    'v7_15' => 'B1', // Garbage (Cambridge B1)
    // Unit 8: Giáo dục
    'v8_9'  => 'B2', // Principal (Cambridge B2)
    'v8_10' => 'B1', // Semester (Cambridge B1)
    'v8_13' => 'A2', // Classmate (Cambridge A2 KET)
    'v8_15' => 'B2', // Absent (Cambridge B2 FCE)
];

$questionLevels = [
    'q1_2'  => 'A2', 'q1_3'  => 'A1', 'q1_6'  => 'B1', 'q1_9'  => 'B1',
    'q2_1'  => 'B1', 'q2_7'  => 'B1', 'q2_8'  => 'A2', 'q2_9'  => 'B1',
    'q3_7'  => 'A2', 'q3_9'  => 'B2', 'q3_10' => 'B2',
    'q4_1'  => 'B1', 'q4_5'  => 'B1', 'q4_6'  => 'B1', 'q4_8'  => 'A2', 'q4_10' => 'A2',
    'q5_10' => 'B1',
    'q7_1'  => 'B1', 'q7_4'  => 'B1', 'q7_5'  => 'B2', 'q7_8'  => 'B1', 'q7_9'  => 'B2',
    'q8_5'  => 'B2', 'q8_9'  => 'B2',
];

$db->beginTransaction();
try {
    // Step 1: Classify NULL vocabularies and questions
    $uV = $db->prepare('UPDATE vocabularies SET cefr_level = ? WHERE id = ? AND cefr_level IS NULL');
    $classifiedV = 0;
    foreach ($vocabLevels as $id => $lvl) {
        $uV->execute([$lvl, $id]);
        $classifiedV += $uV->rowCount();
    }

    $uQ = $db->prepare('UPDATE questions SET cefr_level = ? WHERE id = ? AND cefr_level IS NULL');
    $classifiedQ = 0;
    foreach ($questionLevels as $id => $lvl) {
        $uQ->execute([$lvl, $id]);
        $classifiedQ += $uQ->rowCount();
    }

    // Verify 0 NULL CEFR rows remain
    $remV = (int) $db->query('SELECT COUNT(*) FROM vocabularies WHERE cefr_level IS NULL')->fetchColumn();
    $remQ = (int) $db->query('SELECT COUNT(*) FROM questions WHERE cefr_level IS NULL')->fetchColumn();
    if ($remV > 0 || $remQ > 0) {
        throw new RuntimeException("Still found unclassified rows: vocab=$remV, question=$remQ");
    }

    // Step 2: Reclassify 'interj' -> 'phrase'
    $fixedInterj = $db->exec("UPDATE vocabularies SET type = 'phrase' WHERE type IN ('interj', 'interjection')");

    // Step 3: Standardize vocabulary IDs -> v{unit}_{level}_{01..NN}
    $vocabs = $db->query("SELECT id, unit_id, cefr_level, word
        FROM vocabularies
        ORDER BY unit_id ASC, FIELD(cefr_level, 'A1', 'A2', 'B1', 'B2') ASC, LOWER(word) ASC, id ASC")->fetchAll();

    $vocabCounters = [];
    $vocabMap = [];
    foreach ($vocabs as $idx => $v) {
        $key = 'v' . $v['unit_id'] . '_' . $v['cefr_level'];
        $vocabCounters[$key] = ($vocabCounters[$key] ?? 0) + 1;
        $newId = sprintf('%s_%02d', $key, $vocabCounters[$key]);
        $tmpId = sprintf('tv_%06d', $idx + 1);
        $vocabMap[] = ['old' => $v['id'], 'tmp' => $tmpId, 'new' => $newId];
    }

    $updV = $db->prepare('UPDATE vocabularies SET id = ? WHERE id = ?');
    foreach ($vocabMap as $m) $updV->execute([$m['tmp'], $m['old']]);
    foreach ($vocabMap as $m) $updV->execute([$m['new'], $m['tmp']]);

    // Step 4: Standardize question IDs -> q{unit}_{level}_{01..NN}
    $questions = $db->query("SELECT id, unit_id, cefr_level, type
        FROM questions
        ORDER BY unit_id ASC, FIELD(cefr_level, 'A1', 'A2', 'B1', 'B2') ASC,
                 FIELD(type, 'multipleChoice', 'listening', 'typing', 'arrange') ASC, id ASC")->fetchAll();

    $questionCounters = [];
    $questionMap = [];
    foreach ($questions as $idx => $q) {
        $key = 'q' . $q['unit_id'] . '_' . $q['cefr_level'];
        $questionCounters[$key] = ($questionCounters[$key] ?? 0) + 1;
        $newId = sprintf('%s_%02d', $key, $questionCounters[$key]);
        $tmpId = sprintf('tq_%06d', $idx + 1);
        $questionMap[] = ['old' => $q['id'], 'tmp' => $tmpId, 'new' => $newId];
    }

    $updQ = $db->prepare('UPDATE questions SET id = ? WHERE id = ?');
    $updM = $db->prepare('UPDATE user_mistakes SET question_id = ? WHERE question_id = ?');
    foreach ($questionMap as $m) {
        $updQ->execute([$m['tmp'], $m['old']]);
        $updM->execute([$m['tmp'], $m['old']]);
    }
    foreach ($questionMap as $m) {
        $updQ->execute([$m['new'], $m['tmp']]);
        $updM->execute([$m['new'], $m['tmp']]);
    }

    // Step 5: Seed id_sequences with exact counts
    $seqUpsert = $db->prepare('INSERT INTO id_sequences (seq_key, last_val) VALUES (?, ?)
        ON DUPLICATE KEY UPDATE last_val = GREATEST(last_val, VALUES(last_val))');
    foreach ($vocabCounters as $k => $max) $seqUpsert->execute([$k, $max]);
    foreach ($questionCounters as $k => $max) $seqUpsert->execute([$k, $max]);

    $db->commit();

    echo json_encode([
        'success' => true,
        'backup' => $backupPath,
        'classified_vocabularies' => $classifiedV,
        'classified_questions' => $classifiedQ,
        'reclassified_interj_to_phrase' => $fixedInterj,
        'standardized_vocabularies' => count($vocabMap),
        'standardized_questions' => count($questionMap),
        'sample_vocab_ids' => array_column(array_slice($vocabMap, 0, 5), 'new'),
        'sample_question_ids' => array_column(array_slice($questionMap, 0, 5), 'new'),
    ], JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE) . "\n";
} catch (Throwable $e) {
    if ($db->inTransaction()) $db->rollBack();
    fwrite(STDERR, 'Normalization failed: ' . $e->getMessage() . "\n");
    exit(1);
}
