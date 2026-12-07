<?php
// Included by run.php. Uses its isolated MySQL database and authenticated HTTP client.
require_once __DIR__ . '/../services/CefrDataset.php';
require_once __DIR__ . '/../models/Topic.php';
require_once __DIR__ . '/../models/Vocabulary.php';
$levelTopic = $content->save('topics', ['title' => 'Level isolation']);
$byLevel = [];
foreach (ContentRules::CEFR_LEVELS as $level) {
    $v = $content->save('vocabularies', ['unit_id' => $levelTopic, 'cefr_level' => $level,
        'word' => 'Word ' . $level, 'meaning' => 'Nghĩa ' . $level, 'type' => 'noun']);
    $q = $content->save('questions', ['unit_id' => $levelTopic, 'cefr_level' => $level,
        'type' => 'typing', 'question_text' => 'Write ' . $level, 'correct_answer' => $level]);
    $byLevel[$level] = [$v, $q];
}
$draft = $content->save('vocabularies', ['unit_id' => $levelTopic, 'cefr_level' => 'unclassified', 'word' => 'Pending', 'meaning' => 'Chờ', 'type' => 'noun']);
foreach (ContentRules::CEFR_LEVELS as $level) {
    $vocabs = json_decode($request("/api/vocabularies?unit_id=$levelTopic&level=$level")['body'], true);
    check(count($vocabs) === 1 && $vocabs[0]['id'] === $byLevel[$level][0], "$level API excludes other levels and drafts");
    $qs = json_decode($request("/api/questions?unit_id=$levelTopic&level=$level")['body'], true);
    check(count($qs) === 1 && $qs[0]['id'] === $byLevel[$level][1], "$level question isolation");
    $topicResponse = json_decode($request("/api/topics?id=$levelTopic&level=$level")['body'], true);
    check($topicResponse['cefr_level'] === $level && $topicResponse['vocabulary_count'] === 1 && $topicResponse['question_count'] === 1, "$level topic counts are filtered");
    foreach (['vocabularies','questions'] as $table) {
        $response = $request("/admin/$table/index.php?unit_id=$levelTopic&level=$level");
        check($response['status'] === 200 && str_contains($response['body'], 'value="' . $level . '" selected'), "$level Admin filter");
        $row = $content->find($table, $byLevel[$level][$table === 'vocabularies' ? 0 : 1]);
        $stream = fopen('php://temp', 'r+'); ContentCsv::write($stream, $table, [$row]); rewind($stream);
        $csvRows = ContentCsv::parse(stream_get_contents($stream), $table); fclose($stream);
        check($csvRows[0]['cefr_level'] === $level, "$level CSV preserves level");
        $id = $row['id']; unset($row['id']);
        check($request("/admin/$table/edit.php?id=$id", ['csrf_token' => $csrf] + $row)['status'] === 302, "$level HTTP edit persists level");
    }
}
foreach (['C1','A3','', 'A1%27', 'A1%20OR%201=1'] as $invalid) {
    foreach (['topics','questions?unit_id=1','vocabularies?unit_id=1'] as $path) {
        $separator = str_contains($path, '?') ? '&' : '?';
        check($request('/api/' . $path . $separator . 'level=' . $invalid)['status'] === 400, 'Invalid CEFR query rejected');
    }
}
check($request('/api/topics?level[]=A1')['status'] === 400, 'array level rejected');
$content->delete('questions', $byLevel['B2'][1]);
check(json_decode($request("/api/questions?unit_id=$levelTopic&level=B2")['body'], true) === [], 'empty level never falls back to another band');
check(count(json_decode($request("/api/vocabularies?unit_id=$levelTopic")['body'], true)) === 5, 'cross-level favorites include old draft IDs');
$stream = fopen('php://temp', 'r+');
ContentCsv::write($stream, 'vocabularies', [$content->find('vocabularies', $draft)]);
rewind($stream); $draftRows = ContentCsv::parse(stream_get_contents($stream), 'vocabularies'); fclose($stream);
check($draftRows[0]['cefr_level'] === 'unclassified', 'draft CSV explicitly preserves null level');
$draftRows[0]['id'] = 'v_draft_roundtrip';
ContentCsv::import($db, 'vocabularies', $draftRows);
check($content->find('vocabularies', 'v_draft_roundtrip')['cefr_level'] === null, 'draft import does not assign a fake level');
$exportRows = ContentCsv::parse($request('/admin/export.php?type=vocabularies&level=B1')['body'], 'vocabularies');
check(count(array_filter($exportRows, fn($r) => $r['cefr_level'] !== 'B1')) === 0, 'export filters selected CEFR');
check($request('/admin/export.php?level=C1')['status'] === 400, 'export rejects unsupported level');
rejects(fn() => $content->save('vocabularies', ['unit_id' => $levelTopic, 'word' => 'Missing', 'meaning' => 'M', 'type' => 'noun']), 'new content requires explicit CEFR selection');
rejects(fn() => ContentCsv::parse('id,unit_id,type,question_text,correct_answer,options', 'questions'), 'legacy CSV must be updated explicitly, never defaults all rows to B1');
$seed = CefrDataset::load();
$coverage = [];
foreach ($seed['questions'] as $row) {
    $wire = ContentRules::questionForApi($row);
    check(in_array($wire['cefr_level'], ContentRules::CEFR_LEVELS, true), 'release question has supported level');
    $coverage[$row['unit_id']][$row['cefr_level']][$row['type']] = true;
}
foreach (range(1,8) as $unit) foreach (ContentRules::CEFR_LEVELS as $level) {
    check(count($coverage[$unit][$level]) === 4, "release $unit/$level contains all four question types");
}
