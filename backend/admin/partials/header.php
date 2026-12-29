<?php require_once __DIR__ . '/../includes/auth_check.php'; ?>
<!DOCTYPE html>
<html lang="vi">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title><?= htmlspecialchars($pageTitle ?? 'HisuESL Admin') ?></title>
    <link href="https://cdn.jsdelivr.net/npm/remixicon@4.2.0/fonts/remixicon.css" rel="stylesheet">
    <?php $cssVer = @filemtime(__DIR__ . '/../assets/style.css') ?: '20261229'; ?>
    <link rel="stylesheet" href="<?= htmlspecialchars(adminUrl('assets/style.css') . '?v=' . $cssVer) ?>">
</head>
<body>
    <div class="admin-layout">
        <?php
$flashSuccess = $_SESSION['flash_success'] ?? null;
$flashError = $_SESSION['flash_error'] ?? null;
unset($_SESSION['flash_success'], $_SESSION['flash_error']);
?>
<?php include __DIR__ . '/sidebar.php'; ?>
        <main class="main-content">
            <header class="top-header">
                <button class="sidebar-toggle" onclick="toggleSidebar()">
                    <i class="ri-menu-line"></i>
                </button>
                <div class="header-left">
                    <h1><?= htmlspecialchars($pageTitle ?? 'Dashboard') ?></h1>
                    <?php if (isset($breadcrumb)): ?>
                    <nav class="breadcrumb">
                        <?php foreach ($breadcrumb as $label => $link): ?>
                            <a href="<?= $link ?>"><?= htmlspecialchars($label) ?></a>
                            <span class="separator">/</span>
                        <?php endforeach; ?>
                        <span class="current"><?= htmlspecialchars($pageTitle ?? '') ?></span>
                    </nav>
                    <?php endif; ?>
                </div>
                <div class="header-right">
<?php
if (isSuperAdmin() && isset($db) && $db instanceof PDO):
    $notifUnread = 0;
    $notifRecent = [];
    try {
        require_once __DIR__ . '/../../services/ChatSpamGuardService.php';
        $notifUnread = ChatSpamGuardService::unreadNotificationCount($db);
        $notifRecent = ChatSpamGuardService::recentNotifications($db, 10);
    } catch (Throwable $e) {
        $notifUnread = 0;
        $notifRecent = [];
    }
    $currentReqUri = (string) ($_SERVER['REQUEST_URI'] ?? adminUrl('index.php'));
?>
                    <div class="notif-wrapper" id="notifWrapper" data-csrf="<?= htmlspecialchars(csrfToken(), ENT_QUOTES, 'UTF-8') ?>" data-endpoint="<?= htmlspecialchars(adminUrl('notifications.php'), ENT_QUOTES, 'UTF-8') ?>">
                        <button type="button" class="notif-bell-btn <?= $notifUnread > 0 ? 'has-unread' : '' ?>" id="notifBellBtn" aria-label="Thông báo vi phạm AI" aria-expanded="false" title="Thông báo vi phạm AI">
                            <i class="ri-notification-3-line"></i>
                            <?php if ($notifUnread > 0): ?>
                                <span class="notif-badge" id="notifBadge"><?= $notifUnread > 9 ? '9+' : $notifUnread ?></span>
                            <?php endif; ?>
                        </button>
                        <div class="notif-dropdown" id="notifDropdown" hidden>
                            <div class="notif-dropdown-header">
                                <strong><i class="ri-alarm-warning-line"></i> Cảnh báo spam AI</strong>
                                <?php if ($notifUnread > 0): ?>
                                <form method="POST" action="<?= htmlspecialchars(adminUrl('notifications.php')) ?>" style="display:inline;">
                                    <?= csrfField() ?>
                                    <input type="hidden" name="action" value="mark_all_read">
                                    <input type="hidden" name="back" value="<?= htmlspecialchars($currentReqUri) ?>">
                                    <button type="submit" class="notif-mark-all-btn">Đánh dấu đã đọc</button>
                                </form>
                                <?php endif; ?>
                            </div>
                            <div class="notif-dropdown-list">
                                <?php if (empty($notifRecent)): ?>
                                    <div class="notif-empty">
                                        <i class="ri-shield-check-line"></i>
                                        <span>Chưa có cảnh báo spam nào.</span>
                                    </div>
                                <?php else: ?>
                                    <?php foreach ($notifRecent as $n):
                                        $nUnread = (int) $n['is_read'] === 0;
                                        $nStage = (int) $n['ban_stage'];
                                        $nDur = ChatSpamGuardService::formatDurationVi((int) $n['ban_minutes']);
                                        $nUrl = adminUrl('users/detail.php?uid=' . urlencode((string) $n['user_uid']));
                                    ?>
                                    <a href="<?= htmlspecialchars($nUrl) ?>" class="notif-item <?= $nUnread ? 'unread' : '' ?>" data-notif-id="<?= (int) $n['id'] ?>" data-unread="<?= $nUnread ? '1' : '0' ?>">
                                        <div class="notif-item-icon stage-<?= min(6, max(1, $nStage)) ?>">
                                            <i class="ri-spam-2-line"></i>
                                        </div>
                                        <div class="notif-item-body">
                                            <div class="notif-item-title">
                                                <?= htmlspecialchars((string) $n['title']) ?>
                                            </div>
                                            <div class="notif-item-desc">
                                                <?= htmlspecialchars(mb_substr((string) $n['message'], 0, 110, 'UTF-8')) ?><?= mb_strlen((string) $n['message'], 'UTF-8') > 110 ? '…' : '' ?>
                                            </div>
                                            <div class="notif-item-meta">
                                                <span class="notif-stage-badge stage-<?= min(6, max(1, $nStage)) ?>">Bậc <?= $nStage ?> • <?= htmlspecialchars($nDur) ?></span>
                                                <span><?= htmlspecialchars((string) $n['created_at']) ?></span>
                                            </div>
                                        </div>
                                        <?php if ($nUnread): ?><span class="notif-dot" aria-hidden="true"></span><?php endif; ?>
                                    </a>
                                    <?php endforeach; ?>
                                <?php endif; ?>
                            </div>
                            <div class="notif-dropdown-footer">
                                <a href="<?= htmlspecialchars(adminUrl('notifications.php')) ?>">Xem tất cả thông báo <i class="ri-arrow-right-line"></i></a>
                            </div>
                        </div>
                    </div>
<?php endif; ?>
                    <a href="<?= htmlspecialchars(adminUrl('account.php')) ?>" class="admin-info" style="text-decoration:none;color:inherit;" title="Cài đặt tài khoản">
                        <i class="ri-user-settings-line"></i>
                        <span><?= htmlspecialchars($_SESSION['admin_username'] ?? 'Admin') ?></span>
                    </a>
                    <form method="POST" action="<?= htmlspecialchars(adminUrl('logout.php')) ?>" style="display:inline;">
                        <?= csrfField() ?>
                        <button type="submit" class="btn-logout" title="Đăng xuất" style="cursor:pointer;font:inherit;">
                            <i class="ri-logout-box-r-line"></i>
                            <span>Đăng xuất</span>
                        </button>
                    </form>
                </div>
            </header>
            <div class="content-body">
<?php if ($flashSuccess): ?>
                <div class="alert alert-success" style="margin-bottom:16px;">
                    <i class="ri-check-line"></i> <?= htmlspecialchars($flashSuccess) ?>
                </div>
<?php endif; ?>
<?php if ($flashError): ?>
                <div class="alert alert-error" style="margin-bottom:16px;">
                    <i class="ri-error-warning-line"></i> <?= htmlspecialchars($flashError) ?>
                </div>
<?php endif; ?>
