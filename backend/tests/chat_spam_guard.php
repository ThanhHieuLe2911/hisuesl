<?php
// Automated verification for ChatSpamGuardService: content pre-filters,
// 2 warnings -> escalating ban ladder (20m -> 1h -> 2h -> 4h -> 8h -> 24h),
// probation window (= ban duration), clean reset after surviving ban + probation,
// admin notifications, and manual admin unban.
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }
require_once __DIR__ . '/../config/environment.php';
require_once __DIR__ . '/../services/ChatSpamGuardService.php';

$checks = 0;
function check(bool $cond, string $msg): void {
    global $checks;
    if (!$cond) throw new RuntimeException('FAIL: ' . $msg);
    $checks++;
}

// 1. Pure content detector tests (no DB required)
$validMessages = [
    'Hello!',
    'Giải thích giúp mình từ rhythm và strengths nhé.',
    'What does IELTS, TOEIC, VSTEP, CEFR mean?',
    'My salary is 1000000 VND per month.',
    'Chờ chút... mình đang viết câu này.',
    'She is my mother-in-law.',
    'Phiên âm /ˌɪntrəˈdjuːs/ đọc thế nào?',
    'Xem giúp mình link https://hisuesl.io.vn/admin/superlongpathwithoutanyspaces123456789',
    'aaaa', // exactly 4 identical chars allowed; > 4 (5+) blocked!
    'Tiếp tục',
];
foreach ($validMessages as $msg) {
    $res = ChatSpamGuardService::detectContentSpam($msg);
    check($res['is_spam'] === false, "valid message should pass: {$msg} (got: " . ($res['code'] ?? 'none') . ')');
}

$spamCases = [
    ['123456', 'no_letters'],
    ['???!!!@@@', 'no_letters'],
    ['aaaaa', 'repeated_chars'],
    ['hello!!!!!', 'repeated_chars'],
    ['11111 ok', 'repeated_chars'],
    ['asdasdasdasdasd', 'repeated_pattern'],
    ['a!@#$%^&*()_+=', 'symbol_noise'],
    ['abcdefghijklmnopqrstuvwxyz12345', 'long_gibberish'],
    ['qwertyuiop', 'keyboard_smash'],
    ['asdfghjkl', 'keyboard_smash'],
    ['zxcvbnm', 'keyboard_smash'],
    ['bcdfghj', 'no_vowels'],
    ['abtrplmnkdbe', 'consonant_mash'],
];
foreach ($spamCases as [$msg, $expectedCode]) {
    $res = ChatSpamGuardService::detectContentSpam($msg);
    check($res['is_spam'] === true, "spam message should be flagged: {$msg}");
    check($res['code'] === $expectedCode, "spam code for '{$msg}' expected {$expectedCode}, got " . ($res['code'] ?? 'null'));
}

// 2. Full DB-backed strike, escalating ban, probation & reset verification
$server = connectDatabase();
$dbName = 'hisuesl_spam_test_' . bin2hex(random_bytes(5));
$created = false;
try {
    $server->exec("CREATE DATABASE `$dbName` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci");
    $created = true;
    $db = connectDatabase($dbName);

    // Bootstrap schema cleanly via ensureTables + minimal app_users for notification JOIN
    $db->exec("CREATE TABLE IF NOT EXISTS app_users (
        uid VARCHAR(128) NOT NULL PRIMARY KEY,
        email VARCHAR(255) NOT NULL,
        display_name VARCHAR(255) NOT NULL DEFAULT ''
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");
    ChatSpamGuardService::ensureTables($db);

    $user = ['uid' => 'uid_spam_tester', 'name' => 'Nguyễn Văn Test', 'email' => 'spamtest@example.com'];
    $db->prepare('INSERT INTO app_users (uid, email, display_name) VALUES (?, ?, ?)')
        ->execute([$user['uid'], $user['email'], $user['name']]);

    // Clean initial status
    $st0 = ChatSpamGuardService::status($db, $user['uid']);
    check($st0['is_banned'] === false && $st0['ban_stage'] === 0 && $st0['warning_count'] === 0, 'initial clean state');

    // Legitimate message passes & records duplicate hash
    $ok1 = ChatSpamGuardService::inspectAndEnforce($db, $user, 'Giải thích giúp mình thì hiện tại đơn nhé.');
    check($ok1['allowed'] === true, 'legitimate message allowed');

    // Sending exact same message immediately within 45s -> Warning 1/2 (HTTP 400, 0 notifications)
    $dup1 = ChatSpamGuardService::inspectAndEnforce($db, $user, 'Giải thích giúp mình thì hiện tại đơn nhé.');
    check($dup1['allowed'] === false && $dup1['http_code'] === 400 && $dup1['spam_action'] === 'warning', 'duplicate spam triggers warning 1');
    check($dup1['spam_code'] === 'duplicate_message' && $dup1['status']['warning_count'] === 1, 'warning 1 metadata');
    check(ChatSpamGuardService::unreadNotificationCount($db) === 0, 'warning 1 does not notify admin');

    // Continuation keyword "Tiếp tục" is exempt from duplicate check
    $c1 = ChatSpamGuardService::inspectAndEnforce($db, $user, 'Tiếp tục');
    $c2 = ChatSpamGuardService::inspectAndEnforce($db, $user, 'Tiếp tục');
    check($c1['allowed'] === true && $c2['allowed'] === true, '"Tiếp tục" exempt from duplicate spam');

    // Strike 2 (gibberish) -> Warning 2/2 (HTTP 400, still 0 notifications)
    $w2 = ChatSpamGuardService::inspectAndEnforce($db, $user, 'asdfghjkl');
    check($w2['allowed'] === false && $w2['http_code'] === 400 && $w2['spam_action'] === 'warning', 'strike 2 triggers final warning');
    check($w2['status']['warning_count'] === 2, 'warning_count == 2');
    check(ChatSpamGuardService::unreadNotificationCount($db) === 0, 'warning 2 does not notify admin');

    // Strike 3 -> Stage 1 ban (20 minutes) + Admin notification created!
    $b1 = ChatSpamGuardService::inspectAndEnforce($db, $user, 'aaaaa');
    check($b1['allowed'] === false && $b1['http_code'] === 429 && $b1['spam_action'] === 'banned', 'strike 3 triggers stage 1 ban');
    check($b1['status']['ban_stage'] === 1 && $b1['status']['ban_minutes'] === 20 && $b1['status']['is_banned'] === true, 'stage 1 = 20 minutes');
    check(ChatSpamGuardService::unreadNotificationCount($db) === 1, 'stage 1 ban creates 1 admin notification');

    // Verify probation_until = banned_until + 20 minutes (exact!)
    $diffMin = (int) $db->query("SELECT TIMESTAMPDIFF(MINUTE, banned_until, probation_until) FROM chat_spam_states WHERE user_uid = 'uid_spam_tester'")->fetchColumn();
    check($diffMin === 20, "stage 1 probation equals 20m (got {$diffMin})");

    // Trying to send a valid message while actively banned -> still blocked (active_ban), does NOT escalate stage
    $duringBan = ChatSpamGuardService::inspectAndEnforce($db, $user, 'Xin chào Hisubot');
    check($duringBan['allowed'] === false && $duringBan['http_code'] === 429 && $duringBan['spam_code'] === 'active_ban', 'valid message blocked during active ban');
    check($duringBan['status']['ban_stage'] === 1, 'trying while banned does not escalate stage');

    // Escalation ladder inside probation: Stage 1 (20m) -> 2 (60m) -> 3 (120m) -> 4 (240m) -> 5 (480m) -> 6 (1440m) -> 6 ceiling (1440m)
    $expectedStages = [
        [2, 60],
        [3, 120],
        [4, 240],
        [5, 480],
        [6, 1440],
        [6, 1440],
    ];
    foreach ($expectedStages as $idx => [$expStage, $expMinutes]) {
        // Simulate ban just expired, now inside probation window
        $db->exec("UPDATE chat_spam_states
            SET banned_until = DATE_SUB(NOW(), INTERVAL 1 MINUTE),
                probation_until = DATE_ADD(NOW(), INTERVAL 15 MINUTE)
            WHERE user_uid = 'uid_spam_tester'");

        $probStatus = ChatSpamGuardService::status($db, $user['uid']);
        check($probStatus['is_banned'] === false && $probStatus['in_probation'] === true, "in probation before stage {$expStage}");

        // 1 spam hit during probation IMMEDIATELY escalates (no 2 warnings!)
        $esc = ChatSpamGuardService::inspectAndEnforce($db, $user, 'qwertyuiop');
        check($esc['allowed'] === false && $esc['http_code'] === 429 && $esc['spam_action'] === 'banned', "probation re-offense immediately bans at stage {$expStage}");
        check($esc['status']['ban_stage'] === $expStage && $esc['status']['ban_minutes'] === $expMinutes, "stage {$expStage} = {$expMinutes}m");

        $pDiff = (int) $db->query("SELECT TIMESTAMPDIFF(MINUTE, banned_until, probation_until) FROM chat_spam_states WHERE user_uid = 'uid_spam_tester'")->fetchColumn();
        check($pDiff === $expMinutes, "stage {$expStage} probation equals {$expMinutes}m (got {$pDiff})");
    }
    check(ChatSpamGuardService::unreadNotificationCount($db) === 7, '7 official bans created 7 unread admin notifications');

    // Simulate surviving full ban + probation cleanly -> MUST reset to brand-new clean state (ban_stage = 0)!
    $db->exec("UPDATE chat_spam_states
        SET banned_until = DATE_SUB(NOW(), INTERVAL 48 HOUR),
            probation_until = DATE_SUB(NOW(), INTERVAL 1 MINUTE)
        WHERE user_uid = 'uid_spam_tester'");

    $resetStatus = ChatSpamGuardService::status($db, $user['uid']);
    check($resetStatus['is_banned'] === false && $resetStatus['in_probation'] === false && $resetStatus['ban_stage'] === 0 && $resetStatus['warning_count'] === 0, 'clean reset after ban + probation expires');

    // After clean reset, next spam hit is treated as brand-new clean user (Warning 1/2, NOT instant ban!)
    $freshWarn = ChatSpamGuardService::inspectAndEnforce($db, $user, 'zxcvbnm');
    check($freshWarn['allowed'] === false && $freshWarn['http_code'] === 400 && $freshWarn['spam_action'] === 'warning' && $freshWarn['status']['warning_count'] === 1, 'after clean reset, user starts fresh at warning 1/2');

    // Admin notifications read + mark all read + manual unban
    $notifs = ChatSpamGuardService::recentNotifications($db, 10);
    check(count($notifs) === 7, 'recentNotifications returns 7 alerts');
    ChatSpamGuardService::markNotificationRead($db, (int) $notifs[0]['id']);
    check(ChatSpamGuardService::unreadNotificationCount($db) === 6, 'markNotificationRead decrements unread count');
    ChatSpamGuardService::markAllNotificationsRead($db);
    check(ChatSpamGuardService::unreadNotificationCount($db) === 0, 'markAllNotificationsRead clears all unread');

    // Manual admin unban resets active ban cleanly
    $db->exec("UPDATE chat_spam_states SET ban_stage = 4, banned_until = DATE_ADD(NOW(), INTERVAL 4 HOUR), probation_until = DATE_ADD(NOW(), INTERVAL 8 HOUR) WHERE user_uid = 'uid_spam_tester'");
    check(ChatSpamGuardService::status($db, $user['uid'])['is_banned'] === true, 'user banned before admin unban');
    ChatSpamGuardService::unbanUser($db, $user['uid']);
    $afterUnban = ChatSpamGuardService::status($db, $user['uid']);
    check($afterUnban['is_banned'] === false && $afterUnban['ban_stage'] === 0 && $afterUnban['in_probation'] === false, 'admin unban resets user to clean state');

    echo "OK: {$checks} chat spam guard checks passed.\n";
} finally {
    if ($created) {
        $server->exec("DROP DATABASE IF EXISTS `$dbName`");
    }
}
