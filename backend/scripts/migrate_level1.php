<?php
// Idempotent Level 1 database migration: safe to run multiple times on existing or fresh databases.
require_once __DIR__ . '/../config/environment.php';

final class Level1Migration {
    public static function apply(PDO $db): array {
        $changes = [];

        // 1. Ensure learning_stats exists and has unique stat_date
        $db->exec("CREATE TABLE IF NOT EXISTS learning_stats (
            id            INT PRIMARY KEY AUTO_INCREMENT,
            stat_date     DATE         NOT NULL,
            new_users     INT          DEFAULT 0,
            quizzes_taken INT          DEFAULT 0,
            total_points  INT          DEFAULT 0,
            created_at    TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci");

        if (!self::hasIndex($db, 'learning_stats', 'uniq_stat_date')) {
            // Merge any duplicate stat_date rows before adding unique key
            $dups = $db->query("SELECT stat_date, SUM(new_users) nu, SUM(quizzes_taken) qt, SUM(total_points) tp, MIN(id) keep_id
                FROM learning_stats GROUP BY stat_date HAVING COUNT(*) > 1")->fetchAll();
            foreach ($dups as $d) {
                $db->prepare('UPDATE learning_stats SET new_users=?, quizzes_taken=?, total_points=? WHERE id=?')
                    ->execute([$d['nu'], $d['qt'], $d['tp'], $d['keep_id']]);
                $db->prepare('DELETE FROM learning_stats WHERE stat_date=? AND id<>?')->execute([$d['stat_date'], $d['keep_id']]);
            }
            $db->exec('ALTER TABLE learning_stats ADD UNIQUE KEY uniq_stat_date (stat_date)');
            $changes[] = 'learning_stats.uniq_stat_date';
        }

        // 2. Ensure questions.explanation column exists
        if (self::hasTable($db, 'questions') && !self::hasColumn($db, 'questions', 'explanation')) {
            $db->exec('ALTER TABLE questions ADD COLUMN explanation TEXT NULL AFTER options');
            $changes[] = 'questions.explanation';
        }

        // 3. Upgrade admin_users with role, is_active, last_login_at
        if (self::hasTable($db, 'admin_users')) {
            if (!self::hasColumn($db, 'admin_users', 'role')) {
                $db->exec("ALTER TABLE admin_users ADD COLUMN role VARCHAR(30) NOT NULL DEFAULT 'super_admin' AFTER password");
                $changes[] = 'admin_users.role';
            }
            if (!self::hasColumn($db, 'admin_users', 'is_active')) {
                $db->exec('ALTER TABLE admin_users ADD COLUMN is_active TINYINT(1) NOT NULL DEFAULT 1 AFTER role');
                $changes[] = 'admin_users.is_active';
            }
            if (!self::hasColumn($db, 'admin_users', 'last_login_at')) {
                $db->exec('ALTER TABLE admin_users ADD COLUMN last_login_at TIMESTAMP NULL AFTER is_active');
                $changes[] = 'admin_users.last_login_at';
            }
        }

        // 4. Create all Level 1 tables (strip comment lines before splitting on semicolons)
        $sql = preg_replace('/^\s*--.*$/m', '', (string) file_get_contents(__DIR__ . '/../sql/level1_schema.sql'));
        foreach (preg_split('/;\s*(?:\r?\n|$)/', (string) $sql) as $stmt) {
            $stmt = trim($stmt);
            if ($stmt === '') continue;
            $db->exec($stmt);
        }
        $changes[] = 'level1_tables_ensured';

        return ['applied' => true, 'changes' => $changes];
    }

    private static function hasTable(PDO $db, string $table): bool {
        $stmt = $db->prepare('SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = ?');
        $stmt->execute([$table]);
        return (int) $stmt->fetchColumn() > 0;
    }

    private static function hasColumn(PDO $db, string $table, string $column): bool {
        $stmt = $db->prepare('SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?');
        $stmt->execute([$table, $column]);
        return (int) $stmt->fetchColumn() > 0;
    }

    private static function hasIndex(PDO $db, string $table, string $index): bool {
        $stmt = $db->prepare('SELECT COUNT(*) FROM information_schema.statistics WHERE table_schema = DATABASE() AND table_name = ? AND index_name = ?');
        $stmt->execute([$table, $index]);
        return (int) $stmt->fetchColumn() > 0;
    }
}

if (PHP_SAPI === 'cli' && realpath($_SERVER['SCRIPT_FILENAME'] ?? '') === realpath(__FILE__)) {
    try {
        $db = connectDatabase();
        $result = Level1Migration::apply($db);
        echo json_encode($result, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE) . "\n";
    } catch (Throwable $e) {
        fwrite(STDERR, 'Level 1 migration failed: ' . $e->getMessage() . "\n");
        exit(1);
    }
}
