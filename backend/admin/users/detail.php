<?php
require_once __DIR__ . '/../includes/bootstrap.php';
require_once __DIR__ . '/../../services/ChatSpamGuardService.php';
requireSuperAdmin();
$uid = queryText('uid');
if ($uid === '' || !tableExists($db, 'app_users')) {
    header('Location: index.php');
    exit;
}

$stmt = $db->prepare('SELECT * FROM app_users WHERE uid = ?');
$stmt->execute([$uid]);
$learner = $stmt->fetch(PDO::FETCH_ASSOC);
if (!$learner) {
    $_SESSION['flash_error'] = 'Không tìm thấy học viên.';
    header('Location: index.php');
    exit;
}

$logs = [];
if (tableExists($db, 'quiz_logs')) {
    $lStmt = $db->prepare('SELECT l.*, t.title AS unit_title
        FROM quiz_logs l
        LEFT JOIN topics t ON t.id = l.unit_id
        WHERE l.user_uid = ?
        ORDER BY l.created_at DESC
        LIMIT 30');
    $lStmt->execute([$uid]);
    $logs = $lStmt->fetchAll(PDO::FETCH_ASSOC);
}

$mistakes = [];
if (tableExists($db, 'user_mistakes')) {
    $mStmt = $db->prepare("SELECT m.*, q.question_text, q.correct_answer,
            v.word AS v_word, v.example_sentence AS v_example,
            t.title AS unit_title
        FROM user_mistakes m
        LEFT JOIN questions q ON q.id = m.question_id
        LEFT JOIN vocabularies v
            ON LEFT(m.question_id, 3) IN ('sw_', 'ss_') AND v.id = SUBSTRING(m.question_id, 4)
        LEFT JOIN topics t ON t.id = m.unit_id
        WHERE m.user_uid = ? AND (q.id IS NOT NULL OR v.id IS NOT NULL)
        ORDER BY m.wrong_count DESC, m.last_wrong_at DESC
        LIMIT 20");
    $mStmt->execute([$uid]);
    $mistakes = $mStmt->fetchAll(PDO::FETCH_ASSOC);
}

$spamStatus = ChatSpamGuardService::status($db, $uid);

$pageTitle = 'Chi tiết Học viên';
$currentPage = 'users';
$breadcrumb = ['Dashboard' => adminUrl('index.php'), 'Học viên' => 'index.php'];
include __DIR__ . '/../partials/header.php';
?>

<div class="page-header">
    <h1><?= htmlspecialchars($learner['display_name'] ?: $learner['email']) ?></h1>
    <a href="index.php" class="btn btn-secondary"><i class="ri-arrow-left-line"></i> Quay lại</a>
</div>

<div class="stats-grid" style="margin-bottom:24px;">
    <div class="stat-card topics">
        <div class="stat-icon"><i class="ri-award-line"></i></div>
        <div class="stat-info">
            <h3><?= htmlspecialchars($learner['cefr_level'] ?? 'Chưa chọn') ?></h3>
            <p>Trình độ CEFR</p>
        </div>
    </div>
    <div class="stat-card vocabs">
        <div class="stat-icon"><i class="ri-star-line"></i></div>
        <div class="stat-info">
            <h3><?= number_format((int) $learner['total_points']) ?></h3>
            <p>Tổng điểm</p>
        </div>
    </div>
    <div class="stat-card questions">
        <div class="stat-icon"><i class="ri-fire-line"></i></div>
        <div class="stat-info">
            <h3><?= (int) $learner['day_streak'] ?> ngày</h3>
            <p>Chuỗi học liên tiếp</p>
        </div>
    </div>
</div>

<div class="card" style="margin-bottom:24px;">
    <div class="card-header" style="display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:12px;">
        <h3><i class="ri-shield-user-line"></i> Trạng thái chống spam Trợ lý AI (Hisubot)</h3>
        <?php if ($spamStatus['ban_stage'] > 0 || $spamStatus['warning_count'] > 0): ?>
        <form method="POST" action="<?= htmlspecialchars(adminUrl('notifications.php')) ?>" style="display:inline;" onsubmit="return confirm('Gỡ khóa trò chuyện AI và đặt lại bậc phạt về 0 cho học viên này?');">
            <?= csrfField() ?>
            <input type="hidden" name="action" value="unban_chat">
            <input type="hidden" name="uid" value="<?= htmlspecialchars($uid) ?>">
            <input type="hidden" name="back" value="<?= htmlspecialchars(adminUrl('users/detail.php?uid=' . urlencode($uid))) ?>">
            <button type="submit" class="btn btn-sm btn-primary">
                <i class="ri-lock-unlock-line"></i> Gỡ khóa &amp; đặt lại trạng thái AI
            </button>
        </form>
        <?php endif; ?>
    </div>
    <div style="padding:16px 20px;display:flex;flex-wrap:wrap;gap:18px;align-items:center;justify-content:space-between;">
        <div>
            <?php if ($spamStatus['is_banned']): ?>
                <span class="notif-stage-badge stage-<?= min(6, max(1, (int) $spamStatus['ban_stage'])) ?>">
                    Đang bị khóa chat AI • Bậc <?= (int) $spamStatus['ban_stage'] ?> (<?= htmlspecialchars(ChatSpamGuardService::formatDurationVi((int) $spamStatus['ban_minutes'])) ?>)
                </span>
                <p style="margin-top:8px;font-size:14px;">
                    Còn lại: <strong><?= htmlspecialchars(ChatSpamGuardService::formatRemainingVi((int) $spamStatus['remaining_seconds'])) ?></strong>
                    (gỡ lúc <code><?= htmlspecialchars((string) $spamStatus['banned_until']) ?></code>, thử thách đến <code><?= htmlspecialchars((string) $spamStatus['probation_until']) ?></code>).
                </p>
            <?php elseif ($spamStatus['in_probation']): ?>
                <span class="notif-stage-badge stage-1">
                    Đang trong thời gian thử thách • Bậc <?= (int) $spamStatus['ban_stage'] ?>
                </span>
                <p style="margin-top:8px;font-size:14px;">
                    Hết thử thách sau <strong><?= htmlspecialchars(ChatSpamGuardService::formatRemainingVi((int) $spamStatus['probation_remaining_seconds'])) ?></strong>
                    (<code><?= htmlspecialchars((string) $spamStatus['probation_until']) ?></code>). Nếu không tái phạm sẽ tự động trở về trạng thái sạch.
                </p>
            <?php elseif ($spamStatus['warning_count'] > 0): ?>
                <span class="badge badge-warning">Đang bị cảnh báo spam (<?= (int) $spamStatus['warning_count'] ?>/<?= (int) $spamStatus['warnings_before_ban'] ?>)</span>
            <?php else: ?>
                <span class="badge badge-success">Bình thường (chưa vi phạm hoặc đã sạch thử thách)</span>
            <?php endif; ?>
            <?php if (!empty($spamStatus['last_spam_reason'])): ?>
                <p class="text-muted" style="margin-top:6px;">
                    Lý do gần nhất: <strong><?= htmlspecialchars((string) $spamStatus['last_spam_reason']) ?></strong>
                    <?php if (!empty($spamStatus['last_spam_sample'])): ?>
                        | Mẫu tin: <code><?= htmlspecialchars((string) $spamStatus['last_spam_sample']) ?></code>
                    <?php endif; ?>
                </p>
            <?php endif; ?>
        </div>
        <div class="text-muted">Tổng lượt vi phạm ghi nhận: <strong><?= (int) $spamStatus['total_spam_events'] ?></strong></div>
    </div>
</div>

<div class="card" style="margin-bottom:24px;">
    <div class="card-header"><h3><i class="ri-history-line"></i> Lịch sử làm bài Quiz gần đây (<?= count($logs) ?>)</h3></div>
    <?php if (empty($logs)): ?>
        <div class="empty-state"><p>Học viên chưa nộp bài quiz nào qua máy chủ.</p></div>
    <?php else: ?>
    <div class="table-container">
        <table>
            <thead>
                <tr><th>Thời gian</th><th>Chủ đề</th><th>CEFR</th><th>Đúng/Tổng</th><th>Tỷ lệ</th><th>Điểm</th><th>Kết quả</th></tr>
            </thead>
            <tbody>
                <?php foreach ($logs as $l): ?>
                <tr>
                    <td><?= htmlspecialchars($l['created_at']) ?></td>
                    <td><?= htmlspecialchars($l['unit_title'] ?? ('Unit #' . $l['unit_id'])) ?></td>
                    <td><span class="badge badge-info"><?= htmlspecialchars($l['cefr_level']) ?></span></td>
                    <td><?= (int) $l['correct_count'] ?> / <?= (int) $l['total_questions'] ?></td>
                    <td><?= round((float) $l['accuracy'] * 100) ?>%</td>
                    <td><strong>+<?= (int) $l['points_earned'] ?></strong></td>
                    <td>
                        <?php if ((int) $l['passed'] === 1): ?>
                            <span class="badge badge-success">Đạt</span>
                        <?php else: ?>
                            <span class="badge badge-warning">Cần ôn thêm</span>
                        <?php endif; ?>
                    </td>
                </tr>
                <?php endforeach; ?>
            </tbody>
        </table>
    </div>
    <?php endif; ?>
</div>

<div class="card">
    <div class="card-header"><h3><i class="ri-error-warning-line"></i> Danh sách câu hay sai & Lịch ôn SRS (<?= count($mistakes) ?>)</h3></div>
    <?php if (empty($mistakes)): ?>
        <div class="empty-state"><p>Chưa ghi nhận câu làm sai nào.</p></div>
    <?php else: ?>
    <div class="table-container">
        <table>
            <thead>
                <tr><th>Chủ đề</th><th>CEFR</th><th>Câu hỏi</th><th>Số lần sai</th><th>Chu kỳ ôn</th><th>Hạn ôn tiếp theo</th></tr>
            </thead>
            <tbody>
                <?php foreach ($mistakes as $m):
                    $isSpeakingMistake = ($m['question_text'] === null && $m['v_word'] !== null);
                    $displayPrompt = $isSpeakingMistake
                        ? (str_starts_with((string) $m['question_id'], 'ss_') && trim((string) $m['v_example']) !== ''
                            ? trim((string) $m['v_example'])
                            : trim((string) $m['v_word']))
                        : (string) $m['question_text'];
                ?>
                <tr>
                    <td><?= htmlspecialchars($m['unit_title'] ?? '-') ?></td>
                    <td><span class="badge badge-info"><?= htmlspecialchars($m['cefr_level']) ?></span></td>
                    <td>
                        <?php if ($isSpeakingMistake): ?>
                            <span class="badge" style="background:#e0f2fe;color:#0369a1;margin-right:4px;">Phát âm</span>
                        <?php endif; ?>
                        <?= htmlspecialchars(mb_substr($displayPrompt, 0, 60)) ?>
                    </td>
                    <td><strong style="color:#d63031;"><?= (int) $m['wrong_count'] ?></strong></td>
                    <td><?= (int) $m['interval_days'] ?> ngày</td>
                    <td><?= htmlspecialchars($m['next_review_at'] ?? '-') ?></td>
                </tr>
                <?php endforeach; ?>
            </tbody>
        </table>
    </div>
    <?php endif; ?>
</div>

<?php include __DIR__ . '/../partials/footer.php'; ?>
