<?php
require_once __DIR__ . '/includes/bootstrap.php';
require_once __DIR__ . '/../services/ChatSpamGuardService.php';
requireSuperAdmin();

ChatSpamGuardService::ensureTables($db);

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'POST') {
    verifyCsrf();
    $action = (string) ($_POST['action'] ?? '');
    $isAjax = (($_POST['ajax'] ?? '') === '1')
        || strtolower((string) ($_SERVER['HTTP_X_REQUESTED_WITH'] ?? '')) === 'fetch';

    try {
        if ($action === 'mark_read') {
            $id = (int) ($_POST['id'] ?? 0);
            if ($id > 0) {
                ChatSpamGuardService::markNotificationRead($db, $id);
            }
            if ($isAjax) {
                header('Content-Type: application/json; charset=utf-8');
                echo json_encode([
                    'ok' => true,
                    'unread_count' => ChatSpamGuardService::unreadNotificationCount($db),
                ]);
                exit;
            }
            $redirect = (string) ($_POST['redirect'] ?? '');
            if ($redirect !== '' && str_starts_with($redirect, adminUrl(''))) {
                header('Location: ' . $redirect);
                exit;
            }
            header('Location: ' . adminUrl('notifications.php'));
            exit;
        }

        if ($action === 'mark_all_read') {
            ChatSpamGuardService::markAllNotificationsRead($db);
            if ($isAjax) {
                header('Content-Type: application/json; charset=utf-8');
                echo json_encode(['ok' => true, 'unread_count' => 0]);
                exit;
            }
            $_SESSION['flash_success'] = 'Đã đánh dấu toàn bộ thông báo là đã đọc.';
            $back = (string) ($_POST['back'] ?? '');
            if ($back !== '' && str_starts_with($back, adminUrl(''))) {
                header('Location: ' . $back);
                exit;
            }
            header('Location: ' . adminUrl('notifications.php'));
            exit;
        }

        if ($action === 'unban_chat') {
            $uid = trim((string) ($_POST['uid'] ?? ''));
            if ($uid === '') {
                throw new InvalidArgumentException('Thiếu UID học viên cần gỡ khóa.');
            }
            ChatSpamGuardService::unbanUser($db, $uid);
            $_SESSION['flash_success'] = 'Đã gỡ khóa trò chuyện AI và đặt lại trạng thái sạch cho học viên.';
            $back = (string) ($_POST['back'] ?? '');
            if ($back !== '' && str_starts_with($back, adminUrl(''))) {
                header('Location: ' . $back);
                exit;
            }
            header('Location: ' . adminUrl('users/detail.php?uid=' . urlencode($uid)));
            exit;
        }
    } catch (Throwable $e) {
        if ($isAjax) {
            http_response_code(400);
            header('Content-Type: application/json; charset=utf-8');
            echo json_encode(['ok' => false, 'error' => $e->getMessage()]);
            exit;
        }
        $_SESSION['flash_error'] = $e->getMessage();
        header('Location: ' . adminUrl('notifications.php'));
        exit;
    }
}

$notifications = ChatSpamGuardService::recentNotifications($db, 50);
$unreadTotal = ChatSpamGuardService::unreadNotificationCount($db);

$pageTitle = 'Thông báo vi phạm AI';
$currentPage = 'notifications';
$breadcrumb = ['Dashboard' => adminUrl('index.php')];
include __DIR__ . '/partials/header.php';
?>

<div class="page-header">
    <div>
        <h1>Thông báo vi phạm &amp; Chống spam AI</h1>
        <p class="text-muted">Tự động ghi nhận khi học viên bị khóa trò chuyện Hisubot (Bậc 1 – 6: 20 phút đến 24 giờ).</p>
    </div>
    <?php if ($unreadTotal > 0): ?>
    <form method="POST" action="<?= htmlspecialchars(adminUrl('notifications.php')) ?>" style="display:inline;">
        <?= csrfField() ?>
        <input type="hidden" name="action" value="mark_all_read">
        <button type="submit" class="btn btn-primary">
            <i class="ri-check-double-line"></i> Đánh dấu tất cả đã đọc (<?= $unreadTotal ?>)
        </button>
    </form>
    <?php endif; ?>
</div>

<div class="card">
    <div class="card-header">
        <h3><i class="ri-notification-3-line"></i> Danh sách cảnh báo gần đây (<?= count($notifications) ?>)</h3>
    </div>
    <?php if (empty($notifications)): ?>
        <div class="empty-state">
            <i class="ri-shield-check-line"></i>
            <p>Chưa ghi nhận trường hợp spam trò chuyện AI nào.</p>
        </div>
    <?php else: ?>
    <div class="table-container">
        <table>
            <thead>
                <tr>
                    <th>Trạng thái</th>
                    <th>Thời gian</th>
                    <th>Học viên</th>
                    <th>Mức phạt</th>
                    <th>Chi tiết vi phạm</th>
                    <th>Thao tác</th>
                </tr>
            </thead>
            <tbody>
                <?php foreach ($notifications as $n):
                    $isUnread = (int) $n['is_read'] === 0;
                    $stage = (int) $n['ban_stage'];
                    $dur = ChatSpamGuardService::formatDurationVi((int) $n['ban_minutes']);
                    $who = trim((string) ($n['display_name'] ?? '')) !== ''
                        ? (string) $n['display_name']
                        : (trim((string) ($n['email'] ?? '')) !== '' ? (string) $n['email'] : (string) $n['user_uid']);
                    $detailUrl = adminUrl('users/detail.php?uid=' . urlencode((string) $n['user_uid']));
                ?>
                <tr style="<?= $isUnread ? 'background:#fff7f5;' : '' ?>">
                    <td>
                        <?php if ($isUnread): ?>
                            <span class="badge badge-danger">Mới</span>
                        <?php else: ?>
                            <span class="badge badge-secondary">Đã xem</span>
                        <?php endif; ?>
                    </td>
                    <td style="white-space:nowrap;"><?= htmlspecialchars((string) $n['created_at']) ?></td>
                    <td>
                        <strong><?= htmlspecialchars($who) ?></strong>
                        <?php if (!empty($n['email'])): ?>
                            <br><span class="text-muted"><?= htmlspecialchars((string) $n['email']) ?></span>
                        <?php endif; ?>
                    </td>
                    <td style="white-space:nowrap;">
                        <span class="notif-stage-badge stage-<?= min(6, max(1, $stage)) ?>">
                            Bậc <?= $stage ?> • <?= htmlspecialchars($dur) ?>
                        </span>
                    </td>
                    <td style="max-width:420px;"><?= htmlspecialchars((string) $n['message']) ?></td>
                    <td style="white-space:nowrap;">
                        <a href="<?= htmlspecialchars($detailUrl) ?>" class="btn btn-sm btn-secondary" title="Xem học viên">
                            <i class="ri-eye-line"></i> Chi tiết
                        </a>
                        <?php if ($isUnread): ?>
                        <form method="POST" action="<?= htmlspecialchars(adminUrl('notifications.php')) ?>" style="display:inline;">
                            <?= csrfField() ?>
                            <input type="hidden" name="action" value="mark_read">
                            <input type="hidden" name="id" value="<?= (int) $n['id'] ?>">
                            <button type="submit" class="btn btn-sm btn-primary" title="Đánh dấu đã đọc">
                                <i class="ri-check-line"></i>
                            </button>
                        </form>
                        <?php endif; ?>
                    </td>
                </tr>
                <?php endforeach; ?>
            </tbody>
        </table>
    </div>
    <?php endif; ?>
</div>

<?php include __DIR__ . '/partials/footer.php'; ?>
