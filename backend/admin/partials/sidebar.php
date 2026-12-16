<aside class="sidebar" id="sidebar">
    <div class="sidebar-header">
        <div class="sidebar-logo">
            <i class="ri-graduation-cap-line"></i>
            <span>HisuESL</span>
        </div>
        <button class="sidebar-close" onclick="toggleSidebar()">
            <i class="ri-close-line"></i>
        </button>
    </div>

    <div class="sidebar-user">
        <div class="user-avatar">
            <i class="ri-user-settings-line"></i>
        </div>
        <div class="user-info">
            <span class="user-name"><?= htmlspecialchars($_SESSION['admin_username'] ?? 'Quản trị viên') ?></span>
            <span class="user-role">
                <i class="ri-shield-check-line"></i> <?= isSuperAdmin() ? 'Super Admin' : 'Content Editor' ?>
            </span>
        </div>
    </div>

    <nav class="sidebar-nav">
        <div class="nav-section-label">Quản lý</div>
        <a href="<?= htmlspecialchars(adminUrl('index.php')) ?>" class="nav-item <?= ($currentPage ?? '') === 'dashboard' ? 'active' : '' ?>">
            <i class="ri-dashboard-line"></i>
            <span>Dashboard</span>
        </a>
        <?php if (isSuperAdmin()): ?>
        <a href="<?= htmlspecialchars(adminUrl('users/index.php')) ?>" class="nav-item <?= ($currentPage ?? '') === 'users' ? 'active' : '' ?>">
            <i class="ri-group-line"></i>
            <span>Học viên</span>
        </a>
        <?php endif; ?>
        <a href="<?= htmlspecialchars(adminUrl('topics/index.php')) ?>" class="nav-item <?= ($currentPage ?? '') === 'topics' ? 'active' : '' ?>">
            <i class="ri-book-2-line"></i>
            <span>Topics</span>
        </a>
        <a href="<?= htmlspecialchars(adminUrl('vocabularies/index.php')) ?>" class="nav-item <?= ($currentPage ?? '') === 'vocabularies' ? 'active' : '' ?>">
            <i class="ri-file-word-2-line"></i>
            <span>Vocabularies</span>
        </a>
        <a href="<?= htmlspecialchars(adminUrl('questions/index.php')) ?>" class="nav-item <?= ($currentPage ?? '') === 'questions' ? 'active' : '' ?>">
            <i class="ri-bubble-chart-line"></i>
            <span>Questions</span>
        </a>

        <div class="nav-divider"></div>
        <div class="nav-section-label">Công cụ & Hệ thống</div>
        <a href="<?= htmlspecialchars(adminUrl('export.php')) ?>" class="nav-item <?= ($currentPage ?? '') === 'export' ? 'active' : '' ?>">
            <i class="ri-download-2-line"></i>
            <span>Export CSV</span>
        </a>
        <a href="<?= htmlspecialchars(adminUrl('import.php')) ?>" class="nav-item <?= ($currentPage ?? '') === 'import' ? 'active' : '' ?>">
            <i class="ri-upload-2-line"></i>
            <span>Import CSV</span>
        </a>
        <a href="<?= htmlspecialchars(adminUrl('account.php')) ?>" class="nav-item <?= ($currentPage ?? '') === 'account' ? 'active' : '' ?>">
            <i class="ri-shield-user-line"></i>
            <span><?= isSuperAdmin() ? 'Tài khoản Admin' : 'Đổi mật khẩu' ?></span>
        </a>
    </nav>

    <div class="sidebar-footer">
        <form method="POST" action="<?= htmlspecialchars(adminUrl('logout.php')) ?>" style="width:100%;">
            <?= csrfField() ?>
            <button type="submit" class="nav-item logout-item" style="width:100%;background:none;border:none;cursor:pointer;font:inherit;text-align:left;">
                <i class="ri-logout-box-r-line"></i>
                <span>Đăng xuất</span>
            </button>
        </form>
    </div>
</aside>

<script>
function toggleSidebar() {
    document.getElementById('sidebar').classList.toggle('collapsed');
    document.querySelector('.main-content').classList.toggle('sidebar-collapsed');
}
</script>
