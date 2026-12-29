-- Level 1 Upgrade Schema: User Sync, Server-side Quiz Grading, Mistakes/SRS, OTP, Security & Rate Limiting
-- Idempotent DDL for fresh databases. Existing databases should run: php backend/scripts/migrate_level1.php

CREATE TABLE IF NOT EXISTS app_users (
    uid            VARCHAR(128) NOT NULL PRIMARY KEY,
    email          VARCHAR(255) NOT NULL,
    display_name   VARCHAR(255) NOT NULL DEFAULT '',
    cefr_level     VARCHAR(16) NULL,
    avatar_url     VARCHAR(500) NULL,
    points         INT NOT NULL DEFAULT 0,
    total_points   INT NOT NULL DEFAULT 0,
    day_streak     INT NOT NULL DEFAULT 0,
    hearts         TINYINT NOT NULL DEFAULT 5,
    is_locked      TINYINT(1) NOT NULL DEFAULT 0,
    created_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_active_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_app_users_email (email),
    INDEX idx_app_users_level (cefr_level),
    INDEX idx_app_users_points (total_points)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS quiz_logs (
    id              BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    attempt_id      VARCHAR(64) NOT NULL UNIQUE,
    user_uid        VARCHAR(128) NOT NULL,
    unit_id         INT NOT NULL,
    cefr_level      VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    correct_count   SMALLINT NOT NULL,
    total_questions SMALLINT NOT NULL,
    accuracy        DECIMAL(5,4) NOT NULL,
    passed          TINYINT(1) NOT NULL DEFAULT 0,
    points_earned   INT NOT NULL DEFAULT 0,
    max_streak      SMALLINT NOT NULL DEFAULT 0,
    created_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_quiz_logs_user (user_uid, created_at),
    INDEX idx_quiz_logs_unit (unit_id, cefr_level)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS user_mistakes (
    id             BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    user_uid       VARCHAR(128) NOT NULL,
    question_id    VARCHAR(20) NOT NULL,
    unit_id        INT NOT NULL,
    cefr_level     VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    wrong_count    INT NOT NULL DEFAULT 1,
    correct_streak TINYINT NOT NULL DEFAULT 0,
    ease_factor    DECIMAL(4,2) NOT NULL DEFAULT 2.50,
    interval_days  INT NOT NULL DEFAULT 1,
    next_review_at TIMESTAMP NULL,
    last_wrong_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uniq_user_question (user_uid, question_id),
    INDEX idx_mistakes_review (user_uid, next_review_at),
    INDEX idx_mistakes_question (question_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS otp_codes (
    id         BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    email      VARCHAR(255) NOT NULL,
    code_hash  VARCHAR(255) NOT NULL,
    attempts   TINYINT NOT NULL DEFAULT 0,
    expires_at TIMESTAMP NOT NULL,
    used_at    TIMESTAMP NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_otp_email_created (email, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS admin_login_attempts (
    id           BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    ip_address   VARCHAR(45) NOT NULL,
    username     VARCHAR(100) NOT NULL DEFAULT '',
    attempts     INT NOT NULL DEFAULT 0,
    locked_until TIMESTAMP NULL,
    updated_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uniq_ip_user (ip_address, username)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS api_rate_limits (
    bucket_key VARCHAR(128) NOT NULL PRIMARY KEY,
    hits       INT NOT NULL DEFAULT 0,
    reset_at   TIMESTAMP NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS id_sequences (
    seq_key  VARCHAR(32) NOT NULL PRIMARY KEY,
    last_val INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS chat_spam_states (
    user_uid             VARCHAR(128) NOT NULL PRIMARY KEY,
    warning_count        TINYINT NOT NULL DEFAULT 0,
    warning_window_start TIMESTAMP NULL,
    ban_stage            TINYINT NOT NULL DEFAULT 0,
    banned_until         TIMESTAMP NULL,
    probation_until      TIMESTAMP NULL,
    last_message_hash    CHAR(64) NULL,
    last_message_at      TIMESTAMP NULL,
    last_spam_reason     VARCHAR(255) NULL,
    last_spam_sample     VARCHAR(255) NULL,
    total_spam_events    INT NOT NULL DEFAULT 0,
    updated_at           TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_chat_spam_banned (banned_until),
    INDEX idx_chat_spam_stage (ban_stage)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS admin_notifications (
    id          BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    type        VARCHAR(32) NOT NULL DEFAULT 'chat_spam',
    user_uid    VARCHAR(128) NOT NULL,
    title       VARCHAR(255) NOT NULL,
    message     TEXT NOT NULL,
    ban_stage   TINYINT NOT NULL DEFAULT 0,
    ban_minutes INT NOT NULL DEFAULT 0,
    is_read     TINYINT(1) NOT NULL DEFAULT 0,
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_admin_notif_read_created (is_read, created_at),
    INDEX idx_admin_notif_user (user_uid, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
