<?php
require_once __DIR__ . '/includes/session.php';
require_once __DIR__ . '/../config/database.php';

$error = '';
$flashError = $_SESSION['flash_error'] ?? null;
unset($_SESSION['flash_error']);
if ($flashError) $error = $flashError;

if (isset($_SESSION['admin_id'])) {
    header('Location: index.php');
    exit;
}

$hasLockTable = tableExists($db, 'admin_login_attempts');
$ip = substr(trim((string) ($_SERVER['REMOTE_ADDR'] ?? '127.0.0.1')), 0, 45);

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    verifyCsrf();
    $username = trim($_POST['username'] ?? '');
    $password = $_POST['password'] ?? '';

    if ($username === '' || $password === '') {
        $error = 'Vui lòng nhập đầy đủ tên đăng nhập và mật khẩu.';
    } else {
        $locked = false;
        if ($hasLockTable) {
            $lStmt = $db->prepare('SELECT attempts, TIMESTAMPDIFF(SECOND, NOW(), locked_until) AS lock_rem FROM admin_login_attempts WHERE ip_address = ? AND username = ?');
            $lStmt->execute([$ip, strtolower($username)]);
            $attemptRow = $lStmt->fetch();
            if ($attemptRow && (int) ($attemptRow['lock_rem'] ?? 0) > 0) {
                $mins = (int) ceil(((int) $attemptRow['lock_rem']) / 60);
                $error = "Tài khoản tạm khóa đăng nhập do nhập sai quá nhiều lần. Thử lại sau {$mins} phút.";
                $locked = true;
            }
        }

        if (!$locked) {
            $stmt = $db->prepare('SELECT * FROM admin_users WHERE username = ?');
            $stmt->execute([$username]);
            $admin = $stmt->fetch(PDO::FETCH_ASSOC);

            $isActive = !array_key_exists('is_active', $admin ?: []) || (int) $admin['is_active'] === 1;

            if ($admin && $isActive && password_verify($password, $admin['password'])) {
                if ($hasLockTable) {
                    $db->prepare('DELETE FROM admin_login_attempts WHERE ip_address = ? AND username = ?')
                        ->execute([$ip, strtolower($username)]);
                }
                if (array_key_exists('last_login_at', $admin)) {
                    $db->prepare('UPDATE admin_users SET last_login_at = NOW() WHERE id = ?')->execute([$admin['id']]);
                }
                session_regenerate_id(true);
                $_SESSION['admin_id'] = (int) $admin['id'];
                $_SESSION['admin_username'] = $admin['username'];
                $_SESSION['admin_role'] = $admin['role'] ?? 'super_admin';
                $_SESSION['last_activity'] = time();
                header('Location: index.php');
                exit;
            } else {
                if ($hasLockTable) {
                    $db->prepare('INSERT INTO admin_login_attempts (ip_address, username, attempts, locked_until)
                        VALUES (?, ?, 1, NULL)
                        ON DUPLICATE KEY UPDATE
                            attempts = CASE WHEN locked_until IS NOT NULL AND locked_until <= NOW() THEN 1 ELSE attempts + 1 END,
                            locked_until = CASE
                                WHEN (CASE WHEN locked_until IS NOT NULL AND locked_until <= NOW() THEN 1 ELSE attempts + 1 END) >= 5
                                THEN DATE_ADD(NOW(), INTERVAL 15 MINUTE)
                                ELSE NULL
                            END')
                        ->execute([$ip, strtolower($username)]);
                }
                $error = ($admin && !$isActive)
                    ? 'Tài khoản quản trị này đã bị vô hiệu hóa.'
                    : 'Sai tên đăng nhập hoặc mật khẩu.';
            }
        }
    }
}
?>
<!DOCTYPE html>
<html lang="vi">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Đăng nhập - HisuESL Admin</title>
    <link href="https://cdn.jsdelivr.net/npm/remixicon@4.2.0/fonts/remixicon.css" rel="stylesheet">
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
            min-height: 100vh;
            display: flex;
            align-items: center;
            justify-content: center;
            background: linear-gradient(135deg, #1a1a2e 0%, #16213e 50%, #0f3460 100%);
            font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
            padding: 20px;
        }
        .login-card {
            background: #fff;
            border-radius: 16px;
            box-shadow: 0 20px 60px rgba(0,0,0,0.4);
            width: 100%;
            max-width: 420px;
            padding: 48px 40px;
            text-align: center;
        }
        .login-logo {
            display: flex;
            align-items: center;
            justify-content: center;
            gap: 12px;
            margin-bottom: 32px;
        }
        .login-logo i { font-size: 40px; color: #6c5ce7; }
        .login-logo span { font-size: 28px; font-weight: 700; color: #2d3436; }
        .login-logo small { display: block; font-size: 13px; color: #636e72; font-weight: 400; margin-top: 2px; }
        .form-group { margin-bottom: 20px; text-align: left; }
        .form-group label { display: block; margin-bottom: 8px; font-weight: 600; color: #2d3436; font-size: 14px; }
        .input-wrapper { position: relative; }
        .input-wrapper i { position: absolute; left: 14px; top: 50%; transform: translateY(-50%); color: #b2bec3; font-size: 18px; }
        .form-group input {
            width: 100%;
            padding: 14px 14px 14px 44px;
            border: 2px solid #dfe6e9;
            border-radius: 10px;
            font-size: 15px;
            transition: border-color 0.3s, box-shadow 0.3s;
            outline: none;
        }
        .form-group input:focus {
            border-color: #6c5ce7;
            box-shadow: 0 0 0 4px rgba(108, 92, 231, 0.15);
        }
        .form-group input:focus + i,
        .input-wrapper:hover i { color: #6c5ce7; }
        .btn-login {
            width: 100%;
            padding: 15px;
            background: linear-gradient(135deg, #6c5ce7, #5a4bd4);
            color: white;
            border: none;
            border-radius: 10px;
            font-size: 16px;
            font-weight: 600;
            cursor: pointer;
            transition: all 0.3s;
            margin-top: 8px;
        }
        .btn-login:hover {
            background: linear-gradient(135deg, #5a4bd4, #4834d4);
            transform: translateY(-2px);
            box-shadow: 0 8px 25px rgba(108, 92, 231, 0.4);
        }
        .alert {
            padding: 14px 16px;
            border-radius: 10px;
            margin-bottom: 20px;
            font-size: 14px;
            text-align: left;
        }
        .alert-error { background: #fff5f5; color: #c0392b; border: 1px solid #fab1a0; }
        .alert-error i { margin-right: 8px; }
        .forgot-link { margin-top: 20px; font-size: 13px; color: #636e72; }
    </style>
</head>
<body>
    <div class="login-card">
        <div class="login-logo">
            <i class="ri-graduation-cap-line"></i>
            <div>
                <span>HisuESL</span>
                <small>Admin Panel</small>
            </div>
        </div>

        <?php if ($error): ?>
        <div class="alert alert-error">
            <i class="ri-error-warning-line"></i> <?= htmlspecialchars($error) ?>
        </div>
        <?php endif; ?>

        <form method="POST" autocomplete="off">
            <?= csrfField() ?>
            <div class="form-group">
                <label>Tên đăng nhập</label>
                <div class="input-wrapper">
                    <input type="text" name="username" placeholder="Nhập tên đăng nhập" value="<?= htmlspecialchars($_POST['username'] ?? '') ?>" required autofocus>
                    <i class="ri-user-line"></i>
                </div>
            </div>
            <div class="form-group">
                <label>Mật khẩu</label>
                <div class="input-wrapper">
                    <input type="password" name="password" placeholder="Nhập mật khẩu" required>
                    <i class="ri-lock-line"></i>
                </div>
            </div>
            <button type="submit" class="btn-login">
                <i class="ri-login-box-line"></i> Đăng nhập
            </button>
        </form>

        <p class="forgot-link">
            Bảo vệ chống dò mật khẩu tự động (tối đa 5 lần sai).
        </p>
    </div>
</body>
</html>
