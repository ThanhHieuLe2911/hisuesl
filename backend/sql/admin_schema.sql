-- =============================================
-- HisuESL Admin Panel - Database Migration
-- Chạy file này trong MySQL Workbench trước khi sử dụng Admin Panel
-- =============================================

-- =============================================
-- Bảng admin_users: tài khoản quản trị
-- =============================================
CREATE TABLE IF NOT EXISTS admin_users (
    id            INT PRIMARY KEY AUTO_INCREMENT,
    username      VARCHAR(100) NOT NULL UNIQUE,
    password      VARCHAR(255) NOT NULL,
    role          VARCHAR(30)  NOT NULL DEFAULT 'super_admin',
    is_active     TINYINT(1)   NOT NULL DEFAULT 1,
    last_login_at TIMESTAMP    NULL,
    created_at    TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
);

-- Tài khoản mặc định: admin / admin
-- Hash bcrypt: password_hash('admin', PASSWORD_DEFAULT)
INSERT IGNORE INTO admin_users (username, password, role) VALUES
('admin', '$2y$10$1ZZ9Aa4RYNJdnfrMTOSYNeUv14h9vUiPRoNZxxYTcnyzHbxD642YO', 'super_admin');

-- =============================================
-- Bảng learning_stats: thống kê học tập theo ngày
-- =============================================
CREATE TABLE IF NOT EXISTS learning_stats (
    id            INT PRIMARY KEY AUTO_INCREMENT,
    stat_date     DATE         NOT NULL,
    new_users     INT          DEFAULT 0,
    quizzes_taken INT          DEFAULT 0,
    total_points  INT          DEFAULT 0,
    created_at    TIMESTAMP    DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uniq_stat_date (stat_date)
);
