<?php
require_once __DIR__ . '/includes/bootstrap.php';
$pageTitle = 'Tài khoản Admin';
$currentPage = 'account';
$breadcrumb = ['Dashboard' => adminUrl('index.php')];

$errors = [];
$hasRoleCols = false;
try {
    $cols = $db->query("SHOW COLUMNS FROM admin_users")->fetchAll(PDO::FETCH_COLUMN);
    $hasRoleCols = in_array('role', $cols, true) && in_array('is_active', $cols, true);
} catch (Throwable $e) {
    $hasRoleCols = false;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $action = trim((string) ($_POST['action'] ?? ''));

    if ($action === 'change_password') {
        $current = (string) ($_POST['current_password'] ?? '');
        $newPass = (string) ($_POST['new_password'] ?? '');
        $confirm = (string) ($_POST['confirm_password'] ?? '');

        $stmt = $db->prepare('SELECT password FROM admin_users WHERE id = ?');
        $stmt->execute([$_SESSION['admin_id']]);
        $row = $stmt->fetch();

        if (!$row || !password_verify($current, (string) $row['password'])) {
            $errors[] = 'Mật khẩu hiện tại không chính xác.';
        } elseif (strlen($newPass) < 8) {
            $errors[] = 'Mật khẩu mới phải có ít nhất 8 ký tự.';
        } elseif ($newPass !== $confirm) {
            $errors[] = 'Mật khẩu xác nhận không khớp.';
        } else {
            $db->prepare('UPDATE admin_users SET password = ? WHERE id = ?')
                ->execute([password_hash($newPass, PASSWORD_DEFAULT), $_SESSION['admin_id']]);
            $_SESSION['flash_success'] = 'Đổi mật khẩu quản trị thành công!';
            header('Location: account.php');
            exit;
        }
    } elseif (in_array($action, ['create_admin', 'toggle_admin'], true) && !isSuperAdmin()) {
        requireSuperAdmin();
    } elseif ($action === 'create_admin' && isSuperAdmin() && $hasRoleCols) {
        $username = trim((string) ($_POST['username'] ?? ''));
        $password = (string) ($_POST['password'] ?? '');
        $role = trim((string) ($_POST['role'] ?? 'content_editor'));
        if (!in_array($role, ['super_admin', 'content_editor'], true)) $role = 'content_editor';

        if (!preg_match('/^[a-zA-Z0-9_.-]{3,50}$/', $username)) {
            $errors[] = 'Tên đăng nhập 3–50 ký tự (chỉ gồm chữ, số, _, ., -).';
        } elseif (strlen($password) < 8) {
            $errors[] = 'Mật khẩu tối thiểu 8 ký tự.';
        } else {
            try {
                $db->prepare('INSERT INTO admin_users (username, password, role, is_active) VALUES (?, ?, ?, 1)')
                    ->execute([$username, password_hash($password, PASSWORD_DEFAULT), $role]);
                $_SESSION['flash_success'] = "Đã tạo tài khoản admin '{$username}' thành công!";
                header('Location: account.php');
                exit;
            } catch (PDOException $e) {
                $errors[] = 'Tên đăng nhập đã tồn tại.';
            }
        }
    } elseif ($action === 'toggle_admin' && isSuperAdmin() && $hasRoleCols) {
        $targetId = (int) ($_POST['target_id'] ?? 0);
        if ($targetId === (int) $_SESSION['admin_id']) {
            $errors[] = 'Không thể tự vô hiệu hóa chính mình.';
        } elseif ($targetId > 0) {
            $db->prepare('UPDATE admin_users SET is_active = 1 - is_active WHERE id = ?')->execute([$targetId]);
            $_SESSION['flash_success'] = 'Đã cập nhật trạng thái tài khoản quản trị.';
            header('Location: account.php');
            exit;
        }
    }
}

$admins = [];
if (isSuperAdmin() && $hasRoleCols) {
    $admins = $db->query('SELECT id, username, role, is_active, last_login_at, created_at FROM admin_users ORDER BY id ASC')->fetchAll(PDO::FETCH_ASSOC);
}

include __DIR__ . '/partials/header.php';
?>

<div class="page-header">
    <h1>Tài khoản & Bảo mật Admin</h1>
</div>

<?php if (!empty($errors)): ?>
<div class="alert alert-error" style="margin-bottom:16px;">
    <i class="ri-error-warning-line"></i>
    <div><?php foreach ($errors as $e) echo htmlspecialchars($e) . '<br>'; ?></div>
</div>
<?php endif; ?>

<div class="dashboard-grid">
    <!-- Đổi mật khẩu cá nhân -->
    <div class="card">
        <div class="card-header"><h3><i class="ri-key-2-line"></i> Đổi mật khẩu của bạn</h3></div>
        <form method="POST" autocomplete="off">
            <?= csrfField() ?>
            <input type="hidden" name="action" value="change_password">
            <div class="form-group">
                <label>Mật khẩu hiện tại <span class="required">*</span></label>
                <input type="password" name="current_password" class="form-control" required>
            </div>
            <div class="form-group">
                <label>Mật khẩu mới (tối thiểu 8 ký tự) <span class="required">*</span></label>
                <input type="password" name="new_password" class="form-control" minlength="8" required>
            </div>
            <div class="form-group">
                <label>Nhập lại mật khẩu mới <span class="required">*</span></label>
                <input type="password" name="confirm_password" class="form-control" minlength="8" required>
            </div>
            <button type="submit" class="btn btn-primary"><i class="ri-save-line"></i> Cập nhật mật khẩu</button>
        </form>
    </div>

    <?php if (isSuperAdmin() && $hasRoleCols): ?>
    <!-- Thêm tài khoản quản trị (RBAC) -->
    <div class="card">
        <div class="card-header"><h3><i class="ri-user-add-line"></i> Tạo tài khoản quản trị mới</h3></div>
        <form method="POST" autocomplete="off">
            <?= csrfField() ?>
            <input type="hidden" name="action" value="create_admin">
            <div class="form-group">
                <label>Tên đăng nhập <span class="required">*</span></label>
                <input type="text" name="username" class="form-control" placeholder="VD: editor_a1" required>
            </div>
            <div class="form-group">
                <label>Mật khẩu (tối thiểu 8 ký tự) <span class="required">*</span></label>
                <input type="password" name="password" class="form-control" minlength="8" required>
            </div>
            <div class="form-group">
                <label>Vai trò (RBAC)</label>
                <select name="role" class="form-control">
                    <option value="content_editor">Content Editor (Biên tập học liệu)</option>
                    <option value="super_admin">Super Admin (Toàn quyền)</option>
                </select>
            </div>
            <button type="submit" class="btn btn-primary"><i class="ri-add-line"></i> Tạo tài khoản</button>
        </form>
    </div>
    <?php endif; ?>
</div>

<?php if (isSuperAdmin() && $hasRoleCols && !empty($admins)): ?>
<div class="card" style="margin-top:24px;">
    <div class="card-header"><h3><i class="ri-shield-user-line"></i> Danh sách tài khoản Admin</h3></div>
    <div class="table-container">
        <table>
            <thead>
                <tr><th>ID</th><th>Tên đăng nhập</th><th>Vai trò</th><th>Trạng thái</th><th>Đăng nhập cuối</th><th>Hành động</th></tr>
            </thead>
            <tbody>
                <?php foreach ($admins as $a): ?>
                <tr>
                    <td><?= (int) $a['id'] ?></td>
                    <td><strong><?= htmlspecialchars($a['username']) ?></strong></td>
                    <td><span class="badge <?= $a['role'] === 'super_admin' ? 'badge-accent' : 'badge-info' ?>"><?= htmlspecialchars($a['role']) ?></span></td>
                    <td>
                        <?php if ((int) $a['is_active'] === 1): ?>
                            <span class="badge badge-success">Hoạt động</span>
                        <?php else: ?>
                            <span class="badge badge-danger">Đã khóa</span>
                        <?php endif; ?>
                    </td>
                    <td><?= htmlspecialchars($a['last_login_at'] ?? 'Chưa đăng nhập') ?></td>
                    <td>
                        <?php if ((int) $a['id'] !== (int) $_SESSION['admin_id']): ?>
                        <form method="POST" style="display:inline;">
                            <?= csrfField() ?>
                            <input type="hidden" name="action" value="toggle_admin">
                            <input type="hidden" name="target_id" value="<?= (int) $a['id'] ?>">
                            <button type="submit" class="btn btn-secondary btn-sm">
                                <?= (int) $a['is_active'] === 1 ? 'Vô hiệu hóa' : 'Kích hoạt lại' ?>
                            </button>
                        </form>
                        <?php else: ?>
                        <span class="text-muted">(Đang đăng nhập)</span>
                        <?php endif; ?>
                    </td>
                </tr>
                <?php endforeach; ?>
            </tbody>
        </table>
    </div>
</div>
<?php endif; ?>

<?php include __DIR__ . '/partials/footer.php'; ?>
