<?php
require_once __DIR__ . '/includes/bootstrap.php';
$pageTitle = 'Dashboard';
$currentPage = 'dashboard';

include __DIR__ . '/partials/header.php';

// Content KPIs
$topicCount    = (int) $db->query("SELECT COUNT(*) FROM topics")->fetchColumn();
$vocabCount    = (int) $db->query("SELECT COUNT(*) FROM vocabularies")->fetchColumn();
$questionCount = (int) $db->query("SELECT COUNT(*) FROM questions")->fetchColumn();

// Learner & Activity KPIs (graceful if minimal test DB has only content tables)
$hasAppUsers      = tableExists($db, 'app_users');
$hasQuizLogs      = tableExists($db, 'quiz_logs');
$hasLearningStats = tableExists($db, 'learning_stats');
$hasMistakes      = tableExists($db, 'user_mistakes');

$learnerCount = $hasAppUsers ? (int) $db->query("SELECT COUNT(*) FROM app_users")->fetchColumn() : 0;
$quizLogCount = $hasQuizLogs ? (int) $db->query("SELECT COUNT(*) FROM quiz_logs")->fetchColumn() : 0;

// Daily learning_stats for Chart.js (last 14 days)
$dailyLabels = [];
$dailyQuizzes = [];
$dailyNewUsers = [];
if ($hasLearningStats) {
    $rawStats = $db->query("
        SELECT stat_date, new_users, quizzes_taken, total_points
        FROM learning_stats
        WHERE stat_date >= DATE_SUB(CURDATE(), INTERVAL 13 DAY)
        ORDER BY stat_date ASC
    ")->fetchAll(PDO::FETCH_ASSOC);
    $byDate = [];
    foreach ($rawStats as $row) $byDate[$row['stat_date']] = $row;
    for ($i = 13; $i >= 0; $i--) {
        $d = date('Y-m-d', strtotime("-{$i} days"));
        $dailyLabels[] = date('d/m', strtotime($d));
        $dailyQuizzes[] = (int) ($byDate[$d]['quizzes_taken'] ?? 0);
        $dailyNewUsers[] = (int) ($byDate[$d]['new_users'] ?? 0);
    }
}

// Top 5 most missed questions
$topMistakes = [];
if ($hasMistakes) {
    $topMistakes = $db->query("
        SELECT m.question_id, SUM(m.wrong_count) AS total_wrong, COUNT(DISTINCT m.user_uid) AS affected_users,
               q.question_text, q.cefr_level, t.title AS unit_title
        FROM user_mistakes m
        INNER JOIN questions q ON q.id = m.question_id
        LEFT JOIN topics t ON t.id = q.unit_id
        GROUP BY m.question_id, q.question_text, q.cefr_level, t.title
        ORDER BY total_wrong DESC
        LIMIT 5
    ")->fetchAll(PDO::FETCH_ASSOC);
}

// Question distribution by canonical type
$typeStats = $db->query("
    SELECT type, COUNT(*) as count
    FROM questions GROUP BY type
    ORDER BY count DESC
")->fetchAll(PDO::FETCH_ASSOC);

// Top 5 Units by vocabulary count
$unitStats = $db->query("
    SELECT t.title, COUNT(v.id) as vocab_count
    FROM topics t
    LEFT JOIN vocabularies v ON t.id = v.unit_id
    GROUP BY t.id, t.title
    ORDER BY vocab_count DESC
    LIMIT 5
")->fetchAll(PDO::FETCH_ASSOC);

// CEFR coverage matrix
$levelCoverage = $db->query("SELECT t.id, t.title, l.code,
    (SELECT COUNT(*) FROM vocabularies v WHERE v.unit_id=t.id AND v.cefr_level=l.code) AS vocab_count,
    (SELECT COUNT(*) FROM questions q WHERE q.unit_id=t.id AND q.cefr_level=l.code) AS question_count
    FROM topics t CROSS JOIN cefr_levels l ORDER BY t.id, l.sort_order")->fetchAll();
$pendingV = (int) $db->query('SELECT COUNT(*) FROM vocabularies WHERE cefr_level IS NULL')->fetchColumn();
$pendingQ = (int) $db->query('SELECT COUNT(*) FROM questions WHERE cefr_level IS NULL')->fetchColumn();
?>

<!-- Stats Cards -->
<div class="stats-grid">
    <div class="stat-card topics">
        <div class="stat-icon"><i class="ri-book-2-line"></i></div>
        <div class="stat-info">
            <h3><?= number_format($topicCount) ?></h3>
            <p>Topics</p>
        </div>
    </div>
    <div class="stat-card vocabs">
        <div class="stat-icon"><i class="ri-file-word-2-line"></i></div>
        <div class="stat-info">
            <h3><?= number_format($vocabCount) ?></h3>
            <p>Vocabularies</p>
        </div>
    </div>
    <div class="stat-card questions">
        <div class="stat-icon"><i class="ri-bubble-chart-line"></i></div>
        <div class="stat-info">
            <h3><?= number_format($questionCount) ?></h3>
            <p>Questions</p>
        </div>
    </div>
    <div class="stat-card" style="border-left:4px solid #00b894;">
        <div class="stat-icon" style="background:rgba(0,184,148,0.12);color:#00b894;"><i class="ri-group-line"></i></div>
        <div class="stat-info">
            <h3><?= number_format($learnerCount) ?></h3>
            <p>Học viên</p>
        </div>
    </div>
    <div class="stat-card" style="border-left:4px solid #fdcb6e;">
        <div class="stat-icon" style="background:rgba(253,203,110,0.18);color:#e17055;"><i class="ri-trophy-line"></i></div>
        <div class="stat-info">
            <h3><?= number_format($quizLogCount) ?></h3>
            <p>Lượt làm Quiz</p>
        </div>
    </div>
</div>

<!-- Quick Actions -->
<div class="quick-actions" style="margin-bottom: 24px;">
    <?php if (isSuperAdmin()): ?>
    <a href="users/index.php" class="btn btn-primary"><i class="ri-group-line"></i> Quản lý Học viên</a>
    <?php endif; ?>
    <a href="topics/index.php" class="btn btn-primary"><i class="ri-book-2-line"></i> Quản lý Topics</a>
    <a href="vocabularies/index.php" class="btn btn-primary"><i class="ri-file-word-2-line"></i> Quản lý Vocabularies</a>
    <a href="questions/index.php" class="btn btn-primary"><i class="ri-bubble-chart-line"></i> Quản lý Questions</a>
    <a href="export.php" class="btn btn-secondary"><i class="ri-download-2-line"></i> Export CSV</a>
    <a href="import.php" class="btn btn-secondary"><i class="ri-upload-2-line"></i> Import CSV</a>
</div>

<?php if ($hasLearningStats): ?>
<!-- Real Learning Analytics Chart + Top Mistakes -->
<div class="dashboard-grid" style="margin-bottom: 24px;">
    <div class="card">
        <div class="card-header">
            <h3><i class="ri-line-chart-line"></i> Hoạt động học tập 14 ngày gần nhất</h3>
        </div>
        <div style="position:relative;height:250px;">
            <canvas id="learningStatsChart"></canvas>
        </div>
    </div>

    <div class="card">
        <div class="card-header">
            <h3><i class="ri-error-warning-line"></i> Top câu hỏi hay làm sai</h3>
        </div>
        <?php if (count($topMistakes) > 0): ?>
        <div class="table-container">
            <table>
                <thead>
                    <tr>
                        <th>Câu hỏi</th>
                        <th>CEFR</th>
                        <th>Lượt sai</th>
                    </tr>
                </thead>
                <tbody>
                    <?php foreach ($topMistakes as $m): ?>
                    <tr>
                        <td>
                            <a href="questions/edit.php?id=<?= urlencode($m['question_id']) ?>" style="color:var(--text);text-decoration:none;font-weight:600;">
                                <?= htmlspecialchars(mb_substr($m['question_text'], 0, 48)) ?><?= mb_strlen($m['question_text']) > 48 ? '...' : '' ?>
                            </a>
                            <div style="font-size:12px;color:var(--text-muted);"><?= htmlspecialchars($m['unit_title'] ?? '') ?></div>
                        </td>
                        <td><span class="badge badge-info"><?= htmlspecialchars($m['cefr_level'] ?? '-') ?></span></td>
                        <td><strong style="color:#d63031;"><?= (int) $m['total_wrong'] ?></strong> <span style="font-size:12px;color:var(--text-muted);">(<?= (int) $m['affected_users'] ?> HV)</span></td>
                    </tr>
                    <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <?php else: ?>
        <div class="empty-state">
            <i class="ri-checkbox-circle-line"></i>
            <p>Chưa ghi nhận lỗi sai nào từ học viên.</p>
        </div>
        <?php endif; ?>
    </div>
</div>
<?php endif; ?>

<!-- CEFR Coverage Matrix -->
<div class="card" style="margin-bottom: 24px;">
    <div class="card-header">
        <h3><i class="ri-grid-line"></i> Ma trận học liệu CEFR A1–B2</h3>
    </div>
    <?php if ($pendingV > 0 || $pendingQ > 0): ?>
    <p style="margin-bottom:14px;color:var(--text-muted);font-size:14px;">
        Còn <?= $pendingV ?> từ vựng và <?= $pendingQ ?> câu hỏi chưa gán CEFR.
    </p>
    <?php else: ?>
    <p style="margin-bottom:14px;color:var(--text-muted);font-size:14px;">
        Toàn bộ <strong><?= number_format($vocabCount) ?></strong> từ vựng và <strong><?= number_format($questionCount) ?></strong> câu hỏi đã được phân loại đầy đủ theo chuẩn CEFR A1–B2 (Oxford / Cambridge).
    </p>
    <?php endif; ?>
    <div class="table-container">
        <table>
            <thead><tr><th>Chủ đề</th><th>CEFR</th><th>Từ vựng</th><th>Câu hỏi</th><th>Tình trạng</th></tr></thead>
            <tbody><?php foreach ($levelCoverage as $row): ?>
                <tr>
                    <td><?= htmlspecialchars($row['title']) ?></td>
                    <td><span class="badge badge-info"><?= htmlspecialchars($row['code']) ?></span></td>
                    <td><a href="vocabularies/index.php?unit_id=<?= (int)$row['id'] ?>&amp;level=<?= urlencode($row['code']) ?>"><?= (int)$row['vocab_count'] ?></a></td>
                    <td><a href="questions/index.php?unit_id=<?= (int)$row['id'] ?>&amp;level=<?= urlencode($row['code']) ?>"><?= (int)$row['question_count'] ?></a></td>
                    <td>
                        <?php if ($row['vocab_count'] >= 15 && $row['question_count'] >= 10): ?>
                            <span class="badge badge-success">Đủ bộ khởi đầu</span>
                        <?php else: ?>
                            <span class="badge badge-warning">Cần bổ sung</span>
                        <?php endif; ?>
                    </td>
                </tr>
            <?php endforeach; ?></tbody>
        </table>
    </div>
</div>

<!-- Analytics Grid -->
<div class="dashboard-grid">
    <div class="card">
        <div class="card-header">
            <h3><i class="ri-pie-chart-line"></i> Câu hỏi theo loại</h3>
        </div>
        <?php if (count($typeStats) > 0): ?>
        <div class="table-container">
            <table>
                <thead>
                    <tr>
                        <th>Loại</th>
                        <th>Số lượng</th>
                        <th>Tỷ lệ</th>
                    </tr>
                </thead>
                <tbody>
                    <?php foreach ($typeStats as $s): ?>
                    <?php $percent = $questionCount > 0 ? round($s['count'] / $questionCount * 100, 1) : 0; ?>
                    <tr>
                        <td>
                            <?php
                            $badgeClass = match($s['type']) {
                                'multipleChoice' => 'badge-info',
                                'listening' => 'badge-success',
                                'typing' => 'badge-warning',
                                'arrange' => 'badge-accent',
                                default => 'badge-accent',
                            };
                            $label = ContentRules::QUESTION_TYPES[$s['type']] ?? $s['type'];
                            ?>
                            <span class="badge <?= $badgeClass ?>"><?= htmlspecialchars($label) ?></span>
                        </td>
                        <td><strong><?= (int) $s['count'] ?></strong></td>
                        <td>
                            <div style="display:flex;align-items:center;gap:10px;">
                                <div style="flex:1;height:8px;background:#eee;border-radius:4px;overflow:hidden;">
                                    <div style="width:<?= $percent ?>%;height:100%;background:var(--accent);border-radius:4px;"></div>
                                </div>
                                <span style="font-size:12px;color:var(--text-muted);min-width:40px;"><?= $percent ?>%</span>
                            </div>
                        </td>
                    </tr>
                    <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <?php else: ?>
        <div class="empty-state">
            <i class="ri-file-list-3-line"></i>
            <p>Chưa có câu hỏi nào</p>
        </div>
        <?php endif; ?>
    </div>

    <div class="card">
        <div class="card-header">
            <h3><i class="ri-bar-chart-2-line"></i> Top 5 Unit có nhiều từ nhất</h3>
        </div>
        <?php if (count($unitStats) > 0): ?>
        <div class="table-container">
            <table>
                <thead>
                    <tr>
                        <th>Unit</th>
                        <th>Vocabularies</th>
                    </tr>
                </thead>
                <tbody>
                    <?php foreach ($unitStats as $i => $s): ?>
                    <tr>
                        <td>
                            <div style="display:flex;align-items:center;gap:8px;">
                                <span style="font-weight:700;color:var(--accent);font-size:13px;">#<?= $i + 1 ?></span>
                                <?= htmlspecialchars($s['title']) ?>
                            </div>
                        </td>
                        <td>
                            <div style="display:flex;align-items:center;gap:10px;">
                                <span style="font-weight:700;color:var(--success);"><?= (int) $s['vocab_count'] ?></span>
                                <div style="flex:1;height:8px;background:#eee;border-radius:4px;overflow:hidden;max-width:120px;">
                                    <?php
                                    $maxCount = (int) $unitStats[0]['vocab_count'];
                                    $barWidth = $maxCount > 0 ? round($s['vocab_count'] / $maxCount * 100) : 0;
                                    ?>
                                    <div style="width:<?= $barWidth ?>%;height:100%;background:var(--success);border-radius:4px;"></div>
                                </div>
                            </div>
                        </td>
                    </tr>
                    <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <?php else: ?>
        <div class="empty-state">
            <i class="ri-book-2-line"></i>
            <p>Chưa có topic nào</p>
        </div>
        <?php endif; ?>
    </div>
</div>

<?php if ($hasLearningStats): ?>
<script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.1/dist/chart.umd.min.js"></script>
<script>
(function() {
    const el = document.getElementById('learningStatsChart');
    if (!el || typeof Chart === 'undefined') return;
    new Chart(el, {
        type: 'bar',
        data: {
            labels: <?= json_encode($dailyLabels) ?>,
            datasets: [
                {
                    label: 'Lượt làm Quiz',
                    data: <?= json_encode($dailyQuizzes) ?>,
                    backgroundColor: 'rgba(108, 92, 231, 0.75)',
                    borderRadius: 6
                },
                {
                    label: 'Học viên mới',
                    data: <?= json_encode($dailyNewUsers) ?>,
                    backgroundColor: 'rgba(0, 184, 148, 0.75)',
                    borderRadius: 6
                }
            ]
        },
        options: {
            responsive: true,
            maintainAspectRatio: false,
            scales: {
                y: { beginAtZero: true, ticks: { precision: 0 } }
            }
        }
    });
})();
</script>
<?php endif; ?>

<?php include __DIR__ . '/partials/footer.php'; ?>
