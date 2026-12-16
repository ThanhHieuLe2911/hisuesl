<?php
require_once __DIR__ . '/../includes/bootstrap.php';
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
