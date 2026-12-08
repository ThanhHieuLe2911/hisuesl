<?php
// Included by run.php against its isolated database. Reuse the HTTP test client.
$variants = [
    'multipleChoice' => ['multipleChoice', 'multiplechoice', 'multiple_choice', 'Multiple Choice', ' MULTIPLE-CHOICE '],
    'typing' => ['typing', 'Typing', ' TYPING '],
    'listening' => ['listening', 'Listening', ' LISTENING '],
    'arrange' => ['arrange', 'Arrange', ' ARRANGE '],
];
$examples = [
    'multipleChoice' => ['question_text' => 'Chọn nghĩa của Hello', 'correct_answer' => 'Xin chào', 'options' => "Xin chào\nTạm biệt"],
    'typing' => ['question_text' => 'Gõ từ Hello', 'correct_answer' => 'Hello', 'options' => 'old options must be cleared'],
    'listening' => ['question_text' => 'Good morning', 'correct_answer' => 'Chào buổi sáng', 'options' => "Chào buổi sáng\nChúc ngủ ngon"],
    'arrange' => ['question_text' => 'Sắp xếp câu', 'correct_answer' => '["I","go to","school"]', 'options' => "school\nI\ngo to\nhome"],
];
$typeTopic = $content->save('topics', ['title' => 'Question type regression tests']);
$model = new Question($db);
$assertWire = static function (array $row, string $expectedType) use ($examples): void {
    check($row['type'] === $expectedType, "$expectedType API type is canonical");
    if ($expectedType === 'arrange') {
        check($row['correct_answer'] === ['I', 'go to', 'school'], 'arrange API answer is token array');
        check($row['options'] === ['school', 'I', 'go to', 'home'], 'arrange API preserves distractors and multiword chips');
    } else {
        check($row['correct_answer'] === $examples[$expectedType]['correct_answer'], "$expectedType API answer is unchanged string");
        check($expectedType === 'typing' ? $row['options'] === null
            : $row['options'] === explode("\n", $examples[$expectedType]['options']), "$expectedType API options format");
    }
};

// For every spelling: create, read from DB/API, edit, CSV round trip and delete.
foreach ($variants as $canonical => $aliases) {
    foreach ($aliases as $alias) {
        check(ContentRules::questionType($alias) === $canonical, "$alias normalizes to $canonical");
        $input = ['cefr_level' => 'A2', 'unit_id' => $typeTopic, 'type' => $alias] + $examples[$canonical];
        $id = $content->save('questions', $input);
        check($content->find('questions', $id)['type'] === $canonical, "$alias stored as $canonical");
        $assertWire($model->getById($id), $canonical);
        $content->save('questions', $input, $id);
        $assertWire($model->getById($id), $canonical);

        $stream = fopen('php://temp', 'r+');
        $csvId = 'q_type_' . bin2hex(random_bytes(6));
        ContentCsv::write($stream, 'questions', [array_replace($content->find('questions', $id), ['id' => $csvId, 'type' => $alias])]);
        rewind($stream); $csv = stream_get_contents($stream); fclose($stream);
        check(ContentCsv::import($db, 'questions', ContentCsv::parse($csv, 'questions'))['inserted'] === 1, "$canonical CSV imported");
        $assertWire($model->getById($csvId), $canonical);
        foreach ([$id, $csvId] as $deleteId) {
            $content->delete('questions', $deleteId);
            check($model->getById($deleteId) === null, "$canonical question deleted");
        }
    }
}

// Exercise all sixteen type changes on the same record, including stale options.
foreach ($examples as $from => $example) {
    $id = $content->save('questions', ['cefr_level' => 'A2', 'unit_id' => $typeTopic, 'type' => $from] + $example);
    foreach ($examples as $to => $nextExample) {
        $content->save('questions', ['cefr_level' => 'A2', 'unit_id' => $typeTopic, 'type' => $to] + $nextExample, $id);
        check($content->find('questions', $id)['id'] === $id, "$from -> $to preserves ID");
        $assertWire($model->getById($id), $to);
        // Restore the source so each transition genuinely starts from $from.
        $content->save('questions', ['cefr_level' => 'A2', 'unit_id' => $typeTopic, 'type' => $from] + $example, $id);
    }
    $content->delete('questions', $id);
}

foreach (['multipleChoice', 'listening'] as $type) {
    $input = ['cefr_level' => 'A2', 'unit_id' => $typeTopic, 'type' => $type] + $examples[$type];
    rejects(fn() => ContentRules::question(array_replace($input, ['correct_answer' => 'Missing option'])), "$type rejects wrong answer");
    rejects(fn() => ContentRules::question(array_replace($input, ['options' => "Same\nSame"])), "$type rejects duplicates");
    rejects(fn() => ContentRules::question(array_replace($input, ['options' => 'Only one'])), "$type rejects one option");
    rejects(fn() => ContentRules::question(array_replace($input, ['options' => '[broken'])), "$type rejects invalid JSON");
}
$typingInput = ['cefr_level' => 'A2', 'unit_id' => $typeTopic, 'type' => 'typing'] + $examples['typing'];
rejects(fn() => ContentRules::question(array_replace($typingInput, ['correct_answer' => ' '])), 'typing rejects empty answer');
rejects(fn() => ContentRules::question(array_replace($typingInput, ['correct_answer' => ['Hello']])), 'typing rejects array answer');
check(ContentRules::question($typingInput)['options'] === null, 'typing ignores stale options');
$arrangeInput = ['cefr_level' => 'A2', 'unit_id' => $typeTopic, 'type' => 'arrange'] + $examples['arrange'];
rejects(fn() => ContentRules::question(array_replace($arrangeInput, ['correct_answer' => '[broken'])), 'arrange rejects malformed answer JSON');
rejects(fn() => ContentRules::question(array_replace($arrangeInput, ['correct_answer' => 'I go to work'])), 'arrange rejects missing tokens');
rejects(fn() => ContentRules::question(array_replace($arrangeInput, ['correct_answer' => 'I I school'])), 'arrange rejects excessive repeated tokens');
check(json_decode(ContentRules::question(array_replace($arrangeInput, ['correct_answer' => 'I go to school']))['correct_answer'], true) === ['I', 'go to', 'school'], 'arrange accepts plain sentence with multiword chips');

$assertPublicWire = static function (array $row, string $expectedType) use ($examples): void {
    check($row['type'] === $expectedType, "$expectedType public API type is canonical");
    check(!array_key_exists('correct_answer', $row), "$expectedType public API hides correct_answer");
    if ($expectedType === 'arrange') {
        check($row['options'] === ['school', 'I', 'go to', 'home'], 'arrange public API preserves distractors and multiword chips');
    } else {
        check($expectedType === 'typing' ? $row['options'] === null
            : $row['options'] === explode("\n", $examples[$expectedType]['options']), "$expectedType public API options format");
    }
};

// Each type also passes through real Admin create/edit forms and the public API.
foreach ($examples as $canonical => $example) {
    $alias = strtoupper($canonical);
    $post = ['cefr_level' => 'A2', 'csrf_token' => $csrf, 'unit_id' => $typeTopic, 'type' => $alias] + $example;
    check($request('/admin/questions/create.php', $post)['status'] === 302, "HTTP create $canonical");
    $rows = json_decode($request('/api/questions?unit_id=' . $typeTopic)['body'], true);
    check(count($rows) === 1, "HTTP $canonical single created question");
    $id = $rows[0]['id'];
    $assertPublicWire($rows[0], $canonical);
    $assertWire($model->getById($id), $canonical);
    $filtered = $request('/admin/questions/index.php?type=' . rawurlencode($alias));
    check($filtered['status'] === 200 && str_contains($filtered['body'], 'value="' . $canonical . '" selected'), "HTTP $canonical filter uses canonical type");
    $edit = $request('/admin/questions/edit.php?id=' . $id);
    check(str_contains($edit['body'], 'value="' . $canonical . '" selected'), "HTTP edit selects $canonical");

    // Error redisplay must retain the submitted type, never silently select MC.
    $invalid = array_replace($post, ['question_text' => '']);
    foreach (['/admin/questions/create.php', '/admin/questions/edit.php?id=' . $id] as $url) {
        $errorForm = $request($url, $invalid);
        check($errorForm['status'] === 200 && str_contains($errorForm['body'], 'value="' . $canonical . '" selected'), "HTTP invalid $canonical form retains type");
    }
    $assertWire($model->getById($id), $canonical);
    check($request('/admin/questions/edit.php?id=' . $id, $post)['status'] === 302, "HTTP save $canonical edit");
    $assertPublicWire(json_decode($request('/api/questions?unit_id=' . $typeTopic)['body'], true)[0], $canonical);
    check($request('/admin/questions/delete.php?id=' . $id, ['csrf_token' => $csrf])['status'] === 302, "HTTP delete $canonical");
    check($model->getById($id) === null, "HTTP $canonical deletion persisted");
}
foreach (['', 'essay', 'true_false', 'fill_blank'] as $unsupported) {
    $errorForm = $request('/admin/questions/create.php', ['cefr_level' => 'A2', 'csrf_token' => $csrf, 'unit_id' => $typeTopic, 'type' => $unsupported] + $examples['typing']);
    check($errorForm['status'] === 200 && str_contains($errorForm['body'], 'value="" disabled selected'), 'HTTP unknown type requires an explicit valid choice');
    check($model->getByUnit($typeTopic) === [], 'HTTP unknown type never persisted as multipleChoice');
}

// A distractor may be the whole sentence; a valid two-chip answer still exists.
$ambiguous = ContentRules::question(array_replace($arrangeInput, ['correct_answer' => 'I go', 'options' => '["I go","I","go"]']));
check(json_decode($ambiguous['correct_answer'], true) === ['I', 'go'], 'arrange searches past a single-chip distractor');
$content->delete('topics', $typeTopic);
