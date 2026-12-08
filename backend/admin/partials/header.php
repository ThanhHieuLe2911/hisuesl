<?php require_once __DIR__ . '/../includes/auth_check.php'; ?>
<!DOCTYPE html>
<html lang="vi">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title><?= htmlspecialchars($pageTitle ?? 'HisuESL Admin') ?></title>
    <link href="https://cdn.jsdelivr.net/npm/remixicon@4.2.0/fonts/remixicon.css" rel="stylesheet">
    <link rel="stylesheet" href="<?= htmlspecialchars(adminUrl('assets/style.css')) ?>">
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
