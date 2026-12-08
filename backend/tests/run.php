<?php
// Requires MySQL; creates/removes only its own randomly named test database.
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/../config/environment.php';
require_once __DIR__ . '/../services/ContentCsv.php';
require_once __DIR__ . '/../models/Question.php';
$checks = 0;
function check(bool $condition, string $message): void {
    global $checks;
    if (!$condition) throw new RuntimeException('FAIL: ' . $message);
    $checks++;
}
function rejects(callable $call, string $message): void {
    try { $call(); } catch (InvalidArgumentException $e) { check(true, $message); return; }
    throw new RuntimeException('FAIL: ' . $message);
}

$server = connectDatabase();
$name = 'hisuesl_test_' . bin2hex(random_bytes(6));
$created = false;
$process = null;
$directory = __DIR__ . '/../storage/' . $name;
try {
    $server->exec("CREATE DATABASE `$name` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci");
    $created = true;
    $db = connectDatabase($name);
    $schema = file_get_contents(__DIR__ . '/../sql/content_schema.sql');
    foreach (explode(';', $schema) as $statement) if (trim($statement) !== '') $db->exec($statement);
    $content = new ContentService($db);
    foreach (['multipleChoice', 'multiplechoice', 'multiple_choice', 'Multiple Choice', 'MULTIPLE-CHOICE'] as $alias) {
        check(ContentRules::questionType($alias) === 'multipleChoice', 'canonical question type: ' . $alias);
    }
    rejects(fn() => ContentRules::questionType('essay'), 'unknown type rejected');
    rejects(fn() => ContentRules::positiveId('1abc'), 'invalid numeric ID rejected');
    rejects(fn() => ContentRules::topic(['title' => 'x', 'color' => 'red']), 'invalid color rejected');
    $topic = $content->save('topics', ['title' => 'Test chủ đề', 'color' => '#aabbcc']);
    $other = $content->save('topics', ['title' => 'Other']);
    check($other > $topic, 'topics auto increment');
    $content->save('topics', ['title' => 'Updated topic'], $topic);
    check($content->find('topics', $topic)['title'] === 'Updated topic', 'topic update');
    $vocabData = ['cefr_level' => 'A2', 'unit_id' => $topic, 'word' => 'Kind', 'meaning' => 'Tốt bụng', 'type' => 'adjective'];
    $vocab = $content->save('vocabularies', $vocabData);
    check(is_string($vocab) && strlen($vocab) <= 20, 'vocabulary string ID generated');
    check($content->find('vocabularies', $vocab)['type'] === 'adj', 'vocab type normalized');
    $content->save('vocabularies', array_replace($vocabData, ['cefr_level' => 'A2', 'unit_id' => $other, 'type' => 'verb/noun']), $vocab);
    check($content->find('vocabularies', $vocab)['unit_id'] === $other, 'moving vocabulary preserves ID');
    rejects(fn() => $content->save('vocabularies', array_replace($vocabData, ['cefr_level' => 'A2', 'unit_id' => 2147483647])), 'nonexistent topic rejected');
    rejects(fn() => $content->save('vocabularies', array_replace($vocabData, ['type' => 'multipleChoice'])), 'question type is not a vocab part of speech');
    $q = ['cefr_level' => 'A2', 'unit_id' => $topic, 'type' => 'multiple_choice', 'question_text' => 'Chọn nghĩa', 'correct_answer' => 'Xin chào', 'options' => "*Xin chào\nTạm biệt"];
    $qid = $content->save('questions', $q);
    check($content->find('questions', $qid)['type'] === 'multipleChoice', 'stored canonical type');
    $api = (new Question($db))->getById($qid);
    check($api['options'] === ['Xin chào', 'Tạm biệt'] && $api['unit_id'] === $topic, 'API array and integer types');
    rejects(fn() => ContentRules::question(array_replace($q, ['options' => "Xin chào\nXin chào"])), 'duplicate options rejected');
    rejects(fn() => ContentRules::question(array_replace($q, ['correct_answer' => 'missing'])), 'answer mismatch rejected');
    rejects(fn() => ContentRules::question(array_replace($q, ['options' => '*Tạm biệt' . "\nXin chào"])), 'conflicting starred answer rejected');
    rejects(fn() => ContentRules::question(array_replace($q, ['options' => 'one'])), 'one option rejected');
    rejects(fn() => ContentRules::question(array_replace($q, ['options' => '[broken'])), 'broken JSON rejected');
    $content->save('questions', array_replace($q, ['type' => 'typing', 'correct_answer' => '0']), $qid);
    $api = (new Question($db))->getById($qid);
    check($api['options'] === null && $api['correct_answer'] === '0', 'typing clears stale options and preserves zero');
    $content->save('questions', array_replace($q, ['type' => 'listening']), $qid);
    check((new Question($db))->getById($qid)['type'] === 'listening', 'listening roundtrip');
    $arrange = array_replace($q, ['type' => 'arrange', 'correct_answer' => '["a","credit card"]', 'options' => '["card","a","credit","cash"]']);
    $content->save('questions', $arrange, $qid);
    check((new Question($db))->getById($qid)['correct_answer'] === ['a', 'credit', 'card'], 'legacy grouping normalized with distractors');
    $arrange = array_replace($q, ['type' => 'arrange', 'correct_answer' => 'I go to school', 'options' => "school\ngo to\nI\nhome"]);
    check(json_decode(ContentRules::question($arrange)['correct_answer'], true) === ['I', 'go to', 'school'], 'plain sentence supports multiword chips');
    rejects(fn() => ContentRules::question(array_replace($arrange, ['correct_answer' => 'I I school'])), 'arrange token counts checked');
    rejects(fn() => $content->delete('topics', $topic), 'topic with questions protected');
    rejects(fn() => $content->delete('topics', $other), 'topic with vocabulary protected');
    $content->delete('questions', $qid);
    $next = $content->save('questions', $q);
    check($next !== $qid, 'deleted question ID never reused');
    $content->delete('vocabularies', $vocab);
    check($content->find('vocabularies', $vocab) === null, 'vocabulary delete');
    $content->delete('topics', $other);
    check($content->find('topics', $other) === null, 'empty topic delete');

    // CSV round trip includes all three sections, Vietnamese, quotes and embedded newlines.
    $csvTopic = ['id' => 1000, 'title' => "Tiêu đề, \"quoted\"\nDòng hai", 'description' => "Nội dung\nHai dòng", 'image_path' => 'assets/icons/handshake.png', 'color' => '#AABBCC'];
    $csvVocab = ['cefr_level' => 'A2', 'id' => 'v_csv_1', 'unit_id' => 1000, 'word' => 'Hello', 'meaning' => 'Xin chào', 'pronunciation' => '', 'type' => 'noun', 'example_sentence' => "Hello, \"friend\"\nNext line"];
    $csvQuestion = array_replace($q, ['id' => 'q_csv_1', 'unit_id' => 1000, 'options' => '["Xin chào","Tạm biệt"]']);
    $stream = fopen('php://temp', 'r+');
    foreach (['topics' => $csvTopic, 'vocabularies' => $csvVocab, 'questions' => $csvQuestion] as $table => $row) ContentCsv::write($stream, $table, [$row]);
    rewind($stream); $csv = stream_get_contents($stream); fclose($stream);
    foreach (['topics', 'vocabularies', 'questions'] as $table) {
        $records = ContentCsv::parse("\xEF\xBB\xBF" . $csv, $table);
        check(count($records) === 1, 'CSV selected section: ' . $table);
        check(ContentCsv::import($db, $table, $records)['inserted'] === 1, 'CSV import: ' . $table);
        check(ContentCsv::import($db, $table, $records)['skipped'] === 1, 'CSV duplicate skipped: ' . $table);
    }
    check($content->find('vocabularies', 'v_csv_1')['example_sentence'] === $csvVocab['example_sentence'], 'CSV multiline and ID preserved');
    check($content->find('topics', 1000)['title'] === $csvTopic['title'], 'CSV quotes and Vietnamese preserved');
    rejects(fn() => ContentCsv::import($db, 'questions', [array_replace($csvQuestion, ['id' => 'q_rollback']), array_replace($csvQuestion, ['id' => 'q_invalid', 'type' => 'unknown'])]), 'invalid import rolled back');
    check($content->find('questions', 'q_rollback') === null, 'no partial CSV inserts');
    rejects(fn() => ContentCsv::parse('wrong,header', 'questions'), 'bad CSV header rejected');

    // Exercise actual PHP controllers over HTTP against the isolated database.
    require_once __DIR__ . '/../scripts/migrate_level1.php';
    $db->exec('CREATE TABLE admin_users (id INT PRIMARY KEY AUTO_INCREMENT, username VARCHAR(100) UNIQUE, password VARCHAR(255), created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)');
    $db->prepare('INSERT INTO admin_users (username, password) VALUES (?, ?)')->execute(['test_admin', password_hash('test_password', PASSWORD_DEFAULT)]);
    Level1Migration::apply($db);
    mkdir($directory, 0770, true);
    $socket = stream_socket_server('tcp://127.0.0.1:0');
    $address = stream_socket_get_name($socket, false); fclose($socket);
    $base = 'http://' . $address;
    $testAuthSecret = bin2hex(random_bytes(16));
    $smtpLogFile = $directory . '/smtp.log';
    $envBackup = [];
    $testVars = [
        'DB_NAME' => $name,
        'APP_TEST_AUTH_SECRET' => $testAuthSecret,
        'SMTP_TRANSPORT' => 'log',
        'SMTP_LOG_FILE' => $smtpLogFile,
        'OTP_RESEND_COOLDOWN' => '0',
        'GEMINI_TRANSPORT' => 'mock',
        'FIREBASE_PROJECT_ID' => 'hisu-esl',
    ];
    foreach ($testVars as $k => $v) {
        $envBackup[$k] = getenv($k);
        putenv($k . '=' . $v);
    }
    $process = proc_open([PHP_BINARY, '-d', 'session.save_path=' . realpath($directory), '-S', $address,
        '-t', realpath(__DIR__ . '/..'), realpath(__DIR__ . '/../dev_router.php')],
        [0 => ['pipe', 'r'], 1 => ['file', $directory . '/server.log', 'a'], 2 => ['file', $directory . '/server.log', 'a']], $pipes);
    foreach ($envBackup as $k => $old) {
        if ($old === false) putenv($k); else putenv($k . '=' . $old);
    }
    if (!is_resource($process)) throw new RuntimeException('Cannot start test server.');
    fclose($pipes[0]);
    for ($attempt = 0; $attempt < 30; $attempt++) {
        $socket = @stream_socket_client('tcp://' . $address, $errno, $error, 0.1);
        if ($socket) { fclose($socket); break; }
        usleep(100000);
    }
    $cookie = '';
    $request = static function (string $path, ?array $data = null, ?string $raw = null, ?string $contentType = null) use ($base, &$cookie): array {
        $body = $raw ?? ($data === null ? '' : http_build_query($data));
        $headers = 'Cookie: ' . $cookie . "\r\n";
        if ($data !== null || $raw !== null) $headers .= 'Content-Type: ' . ($contentType ?? 'application/x-www-form-urlencoded') . "\r\n";
        $context = stream_context_create(['http' => ['method' => $data === null && $raw === null ? 'GET' : 'POST', 'header' => $headers,
            'content' => $body, 'ignore_errors' => true, 'follow_location' => 0, 'timeout' => 5]]);
        $response = file_get_contents($base . $path, false, $context);
        check($response !== false && !preg_match('/(?:<b>)?(?:Fatal error|Warning|Parse error)(?:<\/b>)?:/', $response), 'HTTP no PHP runtime errors: ' . $path);
        foreach ($http_response_header as $header) if (preg_match('/^Set-Cookie: ([^;]+)/i', $header, $match)) $cookie = $match[1];
        preg_match('/\s(\d{3})\s/', $http_response_header[0], $status);
        return ['status' => (int) $status[1], 'body' => $response, 'headers' => $http_response_header];
    };
    $token = static function (array $response): string {
        if (!preg_match('/name="csrf_token" value="([a-f0-9]+)"/', $response['body'], $match)) throw new RuntimeException('CSRF field missing.');
        return $match[1];
    };
    check($request('/api/health')['status'] === 200, 'HTTP database health');
    check($request('/api/topics?id=bad')['status'] === 400, 'HTTP invalid topic ID');
    check($request('/api/questions')['status'] === 400, 'HTTP missing unit ID');
    check($request('/api/topics-extra')['status'] === 404, 'HTTP exact routing');
    check($request('/api/topics', [])['status'] === 405, 'HTTP read-only API');
    check($request('/.env')['status'] === 404 && $request('/config/database.php')['status'] === 404, 'HTTP private files blocked');
    foreach (['topics', 'vocabularies', 'questions'] as $table) {
        foreach (['create', 'edit', 'delete'] as $action) {
            check($request("/admin/$table/$action.php?id=$next", ['title' => 'unauthorized'])['status'] === 302, "HTTP auth before $table/$action");
        }
    }
    $login = $request('/admin/login.php');
    check($request('/admin/login.php', ['username' => 'test_admin', 'password' => 'test_password', 'csrf_token' => $token($login)])['status'] === 302, 'HTTP admin login');
    foreach (['topics', 'vocabularies', 'questions'] as $table) {
        check($request("/admin/$table/index.php")['status'] === 200, 'HTTP list: ' . $table);
        check($request("/admin/$table/create.php", [])['status'] === 403, 'HTTP CSRF: ' . $table);
    }
    check($request('/admin/index.php')['status'] === 200, 'HTTP dashboard with MySQL 8 grouping');
    check($request('/admin/questions/index.php?type=multiplechoice')['status'] === 200, 'HTTP filter accepts legacy type');
    check($request('/admin/questions/index.php?type=unknown')['status'] === 400, 'HTTP bad type filter rejected');
    check($request('/admin/vocabularies/index.php?unit_id[]=1')['status'] === 400, 'HTTP array query rejected');
    check($request('/admin/questions/index.php?page=999999999999999999999999')['status'] === 200, 'HTTP pagination bounded');
    check($request('/admin/')['status'] === 200, 'HTTP admin directory route');
    $form = $request('/admin/topics/create.php');
    $csrf = $token($form);
    check($request('/admin/topics/create.php', ['csrf_token' => $csrf, 'title' => 'HTTP topic', 'color' => '#123456'])['status'] === 302, 'HTTP create topic');
    $httpTopic = (int) $db->query("SELECT id FROM topics WHERE title = 'HTTP topic'")->fetchColumn();
    check($httpTopic > 1000, 'HTTP topic gets generated ID');
    check($request('/admin/topics/edit.php?id=' . $httpTopic, ['csrf_token' => $csrf, 'title' => 'HTTP updated', 'color' => '#654321'])['status'] === 302, 'HTTP update topic');
    $questionPost = array_replace($q, ['cefr_level' => 'A2', 'unit_id' => $httpTopic, 'csrf_token' => $csrf]);
    check($request('/admin/questions/create.php', $questionPost)['status'] === 302, 'HTTP create question');
    $httpQ = $db->query('SELECT id FROM questions WHERE unit_id = ' . $httpTopic)->fetchColumn();
    check($request('/admin/questions/edit.php?id=' . $httpQ, array_replace($questionPost, ['type' => 'typing', 'correct_answer' => 'test']))['status'] === 302, 'HTTP update question');
    $api = json_decode($request('/api/questions?unit_id=' . $httpTopic)['body'], true);
    check($api[0]['type'] === 'typing' && $api[0]['options'] === null, 'HTTP app sees question changes');
    $before = (int) $db->query('SELECT COUNT(*) FROM questions')->fetchColumn();
    $request('/admin/questions/create.php', array_replace($questionPost, ['correct_answer' => 'invalid']));
    check((int) $db->query('SELECT COUNT(*) FROM questions')->fetchColumn() === $before, 'HTTP bad question not persisted');
    $vocabPost = array_replace($vocabData, ['cefr_level' => 'A2', 'unit_id' => $httpTopic, 'csrf_token' => $csrf]);
    check($request('/admin/vocabularies/create.php', $vocabPost)['status'] === 302, 'HTTP create vocabulary');
    $httpV = $db->query('SELECT id FROM vocabularies WHERE unit_id = ' . $httpTopic)->fetchColumn();
    check($request('/admin/vocabularies/edit.php?id=' . $httpV, array_replace($vocabPost, ['word' => 'Updated']))['status'] === 302, 'HTTP update vocabulary');
    $request('/admin/topics/delete.php?id=' . $httpTopic);
    check($content->find('topics', $httpTopic) !== null, 'HTTP GET cannot delete');
    $request('/admin/topics/delete.php?id=' . $httpTopic, ['csrf_token' => $csrf]);
    check($content->find('topics', $httpTopic) !== null, 'HTTP parent with children cannot delete');
    check($request('/admin/questions/delete.php?id=' . $httpQ, ['csrf_token' => $csrf])['status'] === 302, 'HTTP delete question');
    check($request('/admin/vocabularies/delete.php?id=' . $httpV, ['csrf_token' => $csrf])['status'] === 302, 'HTTP delete vocabulary');
    check($request('/admin/topics/delete.php?id=' . $httpTopic, ['csrf_token' => $csrf])['status'] === 302, 'HTTP delete topic');
    check($content->find('topics', $httpTopic) === null, 'HTTP topic deleted');
    $export = $request('/admin/export.php');
    check($export['status'] === 200 && count(ContentCsv::parse($export['body'], 'questions')) > 0, 'HTTP CSV export');
    $boundary = 'hisuesl' . bin2hex(random_bytes(8));
    $upload = '';
    foreach (['csrf_token' => $csrf, 'step' => 'upload', 'data_type' => 'questions'] as $key => $value) {
        $upload .= "--$boundary\r\nContent-Disposition: form-data; name=\"$key\"\r\n\r\n$value\r\n";
    }
    $upload .= "--$boundary\r\nContent-Disposition: form-data; name=\"csv_file\"; filename=\"test.csv\"\r\nContent-Type: text/csv\r\n\r\n" . $export['body'] . "\r\n--$boundary--\r\n";
    $preview = $request('/admin/import.php', null, $upload, 'multipart/form-data; boundary=' . $boundary);
    check($preview['status'] === 200 && preg_match('/name="import_token" value="([a-f0-9]+)"/', $preview['body'], $match) === 1, 'HTTP CSV preview');
    $imported = $request('/admin/import.php', ['csrf_token' => $csrf, 'step' => 'preview', 'import_token' => $match[1]]);
    check($imported['status'] === 200 && str_contains($imported['body'], 'Import thành công!'), 'HTTP CSV confirmation');
    check($request('/hisuesl_backend/admin/topics/index.php')['status'] === 200, 'HTTP Apache-compatible prefix');
    require __DIR__ . '/question_types.php';
    require __DIR__ . '/cefr.php';
    require __DIR__ . '/level1_api.php';
    echo "PASS: $checks checks (validation, CRUD, CSV, API, admin HTTP, all question types, Level 1 security/grading/OTP/chat/users).\n";
} finally {
    if (is_resource($process)) { proc_terminate($process); proc_close($process); }
    if ($created && preg_match('/^hisuesl_test_[a-f0-9]{12}$/', $name)) $server->exec("DROP DATABASE `$name`");
    if (is_dir($directory)) {
        foreach (glob($directory . '/*') as $file) if (is_file($file)) unlink($file);
        rmdir($directory);
    }
}
