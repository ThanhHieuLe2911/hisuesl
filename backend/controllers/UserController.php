<?php
require_once __DIR__ . '/../services/FirebaseAuthService.php';
require_once __DIR__ . '/../services/ContentRules.php';

$action = $route[2] ?? '';
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

try {
    $user = FirebaseAuthService::requireUser($db);

    if ($action === 'sync') {
        if ($method !== 'POST') {
            header('Allow: POST, OPTIONS');
            jsonResponse(['error' => 'Method not allowed'], 405);
            return;
        }
        $body = jsonInput();
        $uid = $user['uid'];
        $email = trim((string) ($body['email'] ?? $user['email']));
        if ($email === '') $email = $uid . '@hisuesl.local';
        $displayName = mb_substr(trim((string) ($body['display_name'] ?? $user['name'])), 0, 255);
        $rawLevel = trim((string) ($body['cefr_level'] ?? ''));
        $cefrLevel = null;
        if ($rawLevel !== '') {
            if (preg_match('/\b(A1|A2|B1|B2)\b/i', $rawLevel, $m)) {
                $cefrLevel = strtoupper($m[1]);
            }
        }
        $avatarUrl = isset($body['avatar_url']) && is_string($body['avatar_url'])
            ? mb_substr(trim($body['avatar_url']), 0, 500)
            : null;
        $points = max(0, (int) ($body['points'] ?? 0));
        $totalPoints = max(0, (int) ($body['total_points'] ?? 0));
        $dayStreak = max(0, (int) ($body['day_streak'] ?? 0));
        $hearts = max(0, min(5, (int) ($body['hearts'] ?? 5)));

        $db->beginTransaction();
        try {
            $check = $db->prepare('SELECT uid, is_locked, avatar_url FROM app_users WHERE uid = ? FOR UPDATE');
            $check->execute([$uid]);
            $existing = $check->fetch();

            if (!$existing) {
                $db->prepare('INSERT INTO app_users
                    (uid, email, display_name, cefr_level, avatar_url, points, total_points, day_streak, hearts, is_locked, last_active_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, NOW())')
                    ->execute([$uid, $email, $displayName, $cefrLevel, $avatarUrl, $points, $totalPoints, $dayStreak, $hearts]);

                $db->prepare('INSERT INTO learning_stats (stat_date, new_users, quizzes_taken, total_points)
                    VALUES (CURDATE(), 1, 0, 0)
                    ON DUPLICATE KEY UPDATE new_users = new_users + 1')
                    ->execute();
                $finalAvatar = $avatarUrl;
                $isNew = true;
            } else {
                $finalAvatar = $avatarUrl !== null && $avatarUrl !== '' ? $avatarUrl : $existing['avatar_url'];
                $db->prepare('UPDATE app_users
                    SET email = ?,
                        display_name = CASE WHEN ? <> "" THEN ? ELSE display_name END,
                        cefr_level = COALESCE(?, cefr_level),
                        avatar_url = ?,
                        points = ?,
                        total_points = GREATEST(total_points, ?),
                        day_streak = ?,
                        hearts = ?,
                        last_active_at = NOW()
                    WHERE uid = ?')
                    ->execute([$email, $displayName, $displayName, $cefrLevel, $finalAvatar, $points, $totalPoints, $dayStreak, $hearts, $uid]);
                $isNew = false;
            }
            $db->commit();
        } catch (Throwable $e) {
            if ($db->inTransaction()) $db->rollBack();
            throw $e;
        }

        jsonResponse([
            'synced' => true,
            'is_new' => $isNew,
            'uid' => $uid,
            'cefr_level' => $cefrLevel,
            'avatar_url' => $finalAvatar,
            'is_locked' => false,
        ], 200);
    } elseif ($action === 'mistakes') {
        if ($method !== 'GET') {
            header('Allow: GET, OPTIONS');
            jsonResponse(['error' => 'Method not allowed'], 405);
            return;
        }
        $limit = max(1, min(50, (int) ($_GET['limit'] ?? 20)));
        $dueOnly = isset($_GET['due_only']) && $_GET['due_only'] === '1';
        $sql = 'SELECT m.question_id, m.unit_id, m.cefr_level, m.wrong_count, m.correct_streak,
                       m.interval_days, m.next_review_at, m.last_wrong_at,
                       q.type, q.question_text, q.options, t.title AS unit_title
                FROM user_mistakes m
                INNER JOIN questions q ON q.id = m.question_id
                LEFT JOIN topics t ON t.id = m.unit_id
                WHERE m.user_uid = ?' . ($dueOnly ? ' AND (m.next_review_at IS NULL OR m.next_review_at <= NOW())' : '') .
                ' ORDER BY m.next_review_at ASC, m.wrong_count DESC LIMIT ' . $limit;
        $stmt = $db->prepare($sql);
        $stmt->execute([$user['uid']]);
        $rows = $stmt->fetchAll();
        foreach ($rows as &$r) {
            $r['options'] = $r['options'] === null ? null : json_decode((string) $r['options'], true);
        }
        unset($r);
        jsonResponse(['mistakes' => $rows], 200);
    } else {
        jsonResponse(['error' => 'Endpoint not found'], 404);
    }
} catch (InvalidArgumentException $e) {
    jsonResponse(['error' => $e->getMessage()], 400);
} catch (RuntimeException $e) {
    $code = $e->getCode();
    jsonResponse(['error' => $e->getMessage()], ($code >= 400 && $code < 600) ? $code : 400);
}
