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
     * Reads current bucket usage without incrementing hits (used for quota display).
     */
    public static function status(PDO $db, string $bucket, int $maxHits, int $windowSeconds): array {
        $key = substr($bucket, 0, 128);
        $maxHits = max(1, $maxHits);
        $stmt = $db->prepare('SELECT hits, TIMESTAMPDIFF(SECOND, NOW(), reset_at) AS remaining_sec
            FROM api_rate_limits WHERE bucket_key = ?');
        $stmt->execute([$key]);
        $row = $stmt->fetch();

        if (!$row || (int) $row['remaining_sec'] <= 0) {
            return [
                'limit' => $maxHits,
                'used' => 0,
                'remaining' => $maxHits,
                'retry_after' => 0,
                'window_seconds' => max(1, $windowSeconds),
            ];
        }

        $used = max(0, (int) $row['hits']);
        $remaining = max(0, $maxHits - $used);
        return [
            'limit' => $maxHits,
            'used' => $used,
            'remaining' => $remaining,
            'retry_after' => $remaining === 0 ? max(1, (int) $row['remaining_sec']) : 0,
            'window_seconds' => max(1, $windowSeconds),
        ];
    }

    /**
     * Checks and increments a rate limit bucket. Throws RuntimeException(429) if exceeded.
     */
    public static function check(PDO $db, string $bucket, int $maxHits, int $windowSeconds, ?string $customMessage = null): void {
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
                $msg = $customMessage !== null
                    ? str_replace('{retry}', (string) $retryAfter, $customMessage)
                    : "Bạn thao tác quá nhanh. Vui lòng thử lại sau {$retryAfter} giây.";
                throw new RuntimeException($msg, 429);
            }

            $db->prepare('UPDATE api_rate_limits SET hits = ? WHERE bucket_key = ?')->execute([$hits, $key]);
            if ($ownTx) $db->commit();
        } catch (Throwable $e) {
            if ($ownTx && $db->inTransaction()) $db->rollBack();
            throw $e;
        }
    }
}
