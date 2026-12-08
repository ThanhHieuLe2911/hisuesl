<?php

/**
 * Lightweight MySQL-backed rate limiter for API endpoints.
 * Uses MySQL server clock exclusively (NOW() / TIMESTAMPDIFF) to avoid PHP-vs-MySQL timezone drift.
 */
final class RateLimiter {
    public static function clientIp(): string {
        $ip = trim((string) ($_SERVER['REMOTE_ADDR'] ?? '127.0.0.1'));
        return substr($ip, 0, 45);
    }

    /**
     * Checks and increments a rate limit bucket. Throws RuntimeException(429) if exceeded.
     */
    public static function check(PDO $db, string $bucket, int $maxHits, int $windowSeconds): void {
        $key = substr($bucket, 0, 128);
        $windowSeconds = max(1, $windowSeconds);

        $ownTx = !$db->inTransaction();
        if ($ownTx) $db->beginTransaction();
        try {
            $stmt = $db->prepare('SELECT hits, TIMESTAMPDIFF(SECOND, NOW(), reset_at) AS remaining_sec
                FROM api_rate_limits WHERE bucket_key = ? FOR UPDATE');
            $stmt->execute([$key]);
            $row = $stmt->fetch();

            if (!$row || (int) $row['remaining_sec'] <= 0) {
                $db->prepare('INSERT INTO api_rate_limits (bucket_key, hits, reset_at)
                    VALUES (?, 1, DATE_ADD(NOW(), INTERVAL ? SECOND))
                    ON DUPLICATE KEY UPDATE hits = 1, reset_at = DATE_ADD(NOW(), INTERVAL ? SECOND)')
                    ->execute([$key, $windowSeconds, $windowSeconds]);
                if ($ownTx) $db->commit();
                return;
            }

            $hits = (int) $row['hits'] + 1;
            $retryAfter = max(1, (int) $row['remaining_sec']);
            if ($hits > $maxHits) {
                if ($ownTx) $db->commit();
                header('Retry-After: ' . $retryAfter);
                throw new RuntimeException("Bạn thao tác quá nhanh. Vui lòng thử lại sau {$retryAfter} giây.", 429);
            }

            $db->prepare('UPDATE api_rate_limits SET hits = ? WHERE bucket_key = ?')->execute([$hits, $key]);
            if ($ownTx) $db->commit();
        } catch (Throwable $e) {
            if ($ownTx && $db->inTransaction()) $db->rollBack();
            throw $e;
        }
    }
}
