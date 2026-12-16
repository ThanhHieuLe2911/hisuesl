<?php
require_once __DIR__ . '/../includes/bootstrap.php';
requireSuperAdmin();
$pageTitle = 'Quản lý Học viên';
$currentPage = 'users';
$breadcrumb = ['Dashboard' => adminUrl('index.php')];

if (!tableExists($db, 'app_users')) {
    include __DIR__ . '/../partials/header.php';
    echo '<div class="card"><div class="empty-state"><i class="ri-database-2-line"></i><p>Chưa chạy migration bảng <code>app_users</code>. Hãy chạy <code>php backend/scripts/migrate_level1.php</code>.</p></div></div>';
    include __DIR__ . '/../partials/footer.php';
    exit;
}

// Handle lock / unlock learner POST action
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $uid = trim((string) ($_POST['uid'] ?? ''));
    $action = trim((string) ($_POST['action'] ?? ''));
    if ($uid !== '' && in_array($action, ['lock', 'unlock'], true)) {
        $locked = $action === 'lock' ? 1 : 0;
        $stmt = $db->prepare('UPDATE app_users SET is_locked = ? WHERE uid = ?');
        $stmt->execute([$locked, $uid]);
        $_SESSION['flash_success'] = $locked ? 'Đã tạm khóa tài khoản học viên.' : 'Đã mở khóa tài khoản học viên.';
    }
    header('Location: index.php');
    exit;
}

$keyword     = queryText('search');
$levelFilter = queryText('level');
$statusFilter = queryText('status');
$page        = max(1, min(100000, (int) queryText('page')));
$perPage     = 20;

$where = 'WHERE 1=1';
$params = [];

if ($keyword !== '') {
    $where .= ' AND (u.display_name LIKE ? OR u.email LIKE ? OR u.uid LIKE ?)';
    $params[] = "%$keyword%";
    $params[] = "%$keyword%";
    $params[] = "%$keyword%";
}
if ($levelFilter !== '') {
    if ($levelFilter === 'unclassified') {
        $where .= ' AND u.cefr_level IS NULL';
    } else {
        try { $levelFilter = ContentRules::cefrLevel($levelFilter); }
        catch (InvalidArgumentException $e) { http_response_code(400); exit(htmlspecialchars($e->getMessage())); }
        $where .= ' AND u.cefr_level = ?';
        $params[] = $levelFilter;
    }
}
if ($statusFilter === 'locked') {
    $where .= ' AND u.is_locked = 1';
} elseif ($statusFilter === 'active') {
    $where .= ' AND u.is_locked = 0';
}

$stmtCount = $db->prepare("SELECT COUNT(*) FROM app_users u $where");
$stmtCount->execute($params);
$total = (int) $stmtCount->fetchColumn();
$totalPages = max(1, (int) ceil($total / $perPage));
$page = min($page, $totalPages);
$offset = ($page - 1) * $perPage;

$hasQuizLogs = tableExists($db, 'quiz_logs');
$quizCountExpr = $hasQuizLogs ? '(SELECT COUNT(*) FROM quiz_logs q WHERE q.user_uid = u.uid)' : '0';

$sql = "SELECT u.*, $quizCountExpr AS quiz_count
    FROM app_users u
    $where
    ORDER BY u.last_active_at DESC
    LIMIT $perPage OFFSET $offset";
$stmt = $db->prepare($sql);
$stmt->execute($params);
$users = $stmt->fetchAll(PDO::FETCH_ASSOC);

include __DIR__ . '/../partials/header.php';
$baseUrlPrefix = backendBaseUrl();
?>

<div class="page-header">
    <h1>Học viên (<?= number_format($total) ?>)</h1>
</div>

<div class="toolbar">
    <form method="GET" style="display:flex;flex:1;gap:12px;flex-wrap:wrap;align-items:center;" autocomplete="off">
        <div class="search-box">
            <i class="ri-search-line"></i>
            <input type="text" name="search" placeholder="Tìm tên, email hoặc UID..." value="<?= htmlspecialchars($keyword) ?>">
        </div>
        <?php include __DIR__ . '/../partials/cefr_filter.php'; ?>
        <select name="status" class="form-control" style="min-width:150px;">
            <option value="">Tất cả trạng thái</option>
            <option value="active" <?= $statusFilter === 'active' ? 'selected' : '' ?>>Đang hoạt động</option>
            <option value="locked" <?= $statusFilter === 'locked' ? 'selected' : '' ?>>Đang bị khóa</option>
        </select>
        <button type="submit" class="btn btn-primary btn-sm"><i class="ri-filter-line"></i> Lọc</button>
        <?php if ($keyword || $levelFilter || $statusFilter): ?>
        <a href="index.php" class="btn btn-secondary btn-sm"><i class="ri-refresh-line"></i> Reset</a>
        <?php endif; ?>
    </form>
</div>

<?php if (count($users) === 0): ?>
<div class="card">
    <div class="empty-state">
        <i class="ri-group-line"></i>
        <p>Chưa có học viên nào được đồng bộ từ ứng dụng.</p>
    </div>
</div>
<?php else: ?>
<div class="card" style="padding:0;overflow:hidden;">
    <div class="table-container">
        <table>
            <thead>
                <tr>
                    <th>Học viên</th>
                    <th>CEFR</th>
                    <th>Tổng điểm</th>
                    <th>Streak</th>
                    <th>Số bài Quiz</th>
                    <th>Hoạt động cuối</th>
                    <th>Trạng thái</th>
                    <th style="text-align:center;">Hành động</th>
                </tr>
            </thead>
            <tbody>
                <?php foreach ($users as $u): ?>
                <?php
                $avatarSrc = '';
                if (!empty($u['avatar_url'])) {
                    $avatarSrc = str_starts_with($u['avatar_url'], 'http')
                        ? $u['avatar_url']
                        : $baseUrlPrefix . '/' . ltrim($u['avatar_url'], '/');
                }
                ?>
                <tr>
                    <td>
                        <div style="display:flex;align-items:center;gap:10px;">
                            <?php if ($avatarSrc !== ''): ?>
                                <img src="<?= htmlspecialchars($avatarSrc) ?>" alt="avatar" style="width:36px;height:36px;border-radius:50%;object-fit:cover;border:1px solid #dfe6e9;">
                            <?php else: ?>
                                <div style="width:36px;height:36px;border-radius:50%;background:var(--accent-light);color:var(--accent);display:flex;align-items:center;justify-content:center;font-weight:700;">
                                    <?= htmlspecialchars(mb_strtoupper(mb_substr($u['display_name'] ?: $u['email'], 0, 1))) ?>
                                </div>
                            <?php endif; ?>
                            <div>
                                <div style="font-weight:600;"><?= htmlspecialchars($u['display_name'] ?: '(Chưa đặt tên)') ?></div>
                                <div style="font-size:12px;color:var(--text-muted);"><?= htmlspecialchars($u['email']) ?></div>
                            </div>
                        </div>
                    </td>
                    <td><span class="badge badge-info"><?= htmlspecialchars($u['cefr_level'] ?? 'Chưa chọn') ?></span></td>
                    <td><strong><?= number_format((int) $u['total_points']) ?></strong></td>
                    <td><?= (int) $u['day_streak'] ?> ngày</td>
                    <td><?= (int) $u['quiz_count'] ?></td>
                    <td><span class="text-muted" style="font-size:13px;"><?= htmlspecialchars($u['last_active_at']) ?></span></td>
                    <td>
                        <?php if ((int) $u['is_locked'] === 1): ?>
                            <span class="badge badge-danger">Đã khóa</span>
                        <?php else: ?>
                            <span class="badge badge-success">Hoạt động</span>
                        <?php endif; ?>
                    </td>
                    <td>
                        <div class="btn-group" style="justify-content:center;">
                            <a href="detail.php?uid=<?= urlencode($u['uid']) ?>" class="action-btn edit" title="Xem chi tiết">
                                <i class="ri-eye-line"></i>
                            </a>
                            <form method="POST" style="display:inline;">
                                <?= csrfField() ?>
                                <input type="hidden" name="uid" value="<?= htmlspecialchars($u['uid']) ?>">
                                <input type="hidden" name="action" value="<?= (int) $u['is_locked'] === 1 ? 'unlock' : 'lock' ?>">
                                <button type="submit" class="action-btn <?= (int) $u['is_locked'] === 1 ? 'edit' : 'delete' ?>" style="border:none;cursor:pointer;"
                                        title="<?= (int) $u['is_locked'] === 1 ? 'Mở khóa tài khoản' : 'Tạm khóa tài khoản' ?>">
                                    <i class="<?= (int) $u['is_locked'] === 1 ? 'ri-lock-unlock-line' : 'ri-lock-line' ?>"></i>
                                </button>
                            </form>
                        </div>
                    </td>
                </tr>
                <?php endforeach; ?>
            </tbody>
        </table>
    </div>
</div>

<?php if ($totalPages > 1): ?>
<div class="pagination-wrapper">
    <div class="pagination-info">
        Hiển thị <?= (($page - 1) * $perPage) + 1 ?> - <?= min($page * $perPage, $total) ?> trong <?= number_format($total) ?> học viên
    </div>
    <div class="pagination">
        <?php
        $qp = [];
        if ($keyword) $qp['search'] = $keyword;
        if ($levelFilter) $qp['level'] = $levelFilter;
        if ($statusFilter) $qp['status'] = $statusFilter;
        $baseUrl = 'index.php?' . http_build_query($qp);
        ?>
        <?php if ($page > 1): ?><a href="<?= $baseUrl ?>&page=<?= $page - 1 ?>"><i class="ri-arrow-left-s-line"></i></a><?php endif; ?>
        <span class="active"><?= $page ?> / <?= $totalPages ?></span>
        <?php if ($page < $totalPages): ?><a href="<?= $baseUrl ?>&page=<?= $page + 1 ?>"><i class="ri-arrow-right-s-line"></i></a><?php endif; ?>
    </div>
</div>
<?php endif; ?>
<?php endif; ?>

<?php include __DIR__ . '/../partials/footer.php'; ?>
