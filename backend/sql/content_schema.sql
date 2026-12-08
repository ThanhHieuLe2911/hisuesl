-- MySQL 8 content schema. Existing databases use scripts/migrate_content.php.
CREATE TABLE IF NOT EXISTS cefr_levels (
    code VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    sort_order TINYINT NOT NULL UNIQUE
) ENGINE=InnoDB;
INSERT IGNORE INTO cefr_levels (code, sort_order) VALUES ('A1',1),('A2',2),('B1',3),('B2',4);
CREATE TABLE IF NOT EXISTS topics (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    description TEXT,
    image_path VARCHAR(255),
    color VARCHAR(20),
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS vocabularies (
    id VARCHAR(20) NOT NULL PRIMARY KEY,
    unit_id INT NOT NULL,
    cefr_level VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin NULL,
    word VARCHAR(255) NOT NULL,
    meaning VARCHAR(255) NOT NULL,
    pronunciation VARCHAR(100),
    type VARCHAR(50),
    example_sentence TEXT,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_unit_id (unit_id),
    INDEX idx_vocab_level_unit (cefr_level, unit_id),
    FOREIGN KEY (cefr_level) REFERENCES cefr_levels(code),
    FOREIGN KEY (unit_id) REFERENCES topics(id) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS questions (
    id VARCHAR(20) NOT NULL PRIMARY KEY,
    unit_id INT NOT NULL,
    cefr_level VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin NULL,
    type VARCHAR(50) NOT NULL,
    question_text TEXT NOT NULL,
    correct_answer TEXT NOT NULL,
    options JSON,
    explanation TEXT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_unit_id (unit_id),
    INDEX idx_question_level_unit (cefr_level, unit_id),
    FOREIGN KEY (cefr_level) REFERENCES cefr_levels(code),
    FOREIGN KEY (unit_id) REFERENCES topics(id) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS id_sequences (
    seq_key  VARCHAR(32) NOT NULL PRIMARY KEY,
    last_val INT NOT NULL DEFAULT 0
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
