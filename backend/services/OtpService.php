<?php
require_once __DIR__ . '/SmtpMailer.php';
require_once __DIR__ . '/RateLimiter.php';

/**
 * Server-side OTP generation, bcrypt-hashed storage, TTL expiry (5 min),
 * resend cooldown (60s), and max attempt protection (5 tries).
 * Uses MySQL server clock exclusively to avoid PHP-vs-MySQL timezone drift.
 */
final class OtpService {
    public const TTL_SECONDS = 300;       // 5 minutes
    public const RESEND_COOLDOWN = 60;    // 60 seconds
    public const MAX_ATTEMPTS = 5;

    private PDO $db;
    public function __construct(PDO $db) { $this->db = $db; }

    public function send(string $rawEmail): array {
        $email = strtolower(trim($rawEmail));
        if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 255) {
            throw new InvalidArgumentException('Địa chỉ email không hợp lệ.');
        }

        // Rate limit per IP and per email
        RateLimiter::check($this->db, 'otp_ip:' . RateLimiter::clientIp(), 10, 900);
        RateLimiter::check($this->db, 'otp_email:' . hash('sha256', $email), 5, 900);

        // Enforce 60-second resend cooldown (skipped only if test disables cooldown)
        $cooldown = (int) envValue('OTP_RESEND_COOLDOWN', (string) self::RESEND_COOLDOWN);
        if ($cooldown > 0) {
            $stmt = $this->db->prepare('SELECT TIMESTAMPDIFF(SECOND, created_at, NOW()) AS elapsed
                FROM otp_codes WHERE email = ? ORDER BY id DESC LIMIT 1');
            $stmt->execute([$email]);
            $last = $stmt->fetch();
            if ($last !== false) {
                $elapsed = (int) $last['elapsed'];
                if ($elapsed >= 0 && $elapsed < $cooldown) {
                    $wait = $cooldown - $elapsed;
                    throw new RuntimeException("Vui lòng đợi {$wait} giây trước khi gửi lại mã OTP.", 429);
                }
            }
        }

        $otp = str_pad((string) random_int(0, 999999), 6, '0', STR_PAD_LEFT);
        $hash = password_hash($otp, PASSWORD_DEFAULT);

        // Invalidate previous unused codes for this email
        $this->db->prepare('UPDATE otp_codes SET used_at = NOW() WHERE email = ? AND used_at IS NULL')->execute([$email]);
        $this->db->prepare('INSERT INTO otp_codes (email, code_hash, attempts, expires_at)
            VALUES (?, ?, 0, DATE_ADD(NOW(), INTERVAL ? SECOND))')
            ->execute([$email, $hash, self::TTL_SECONDS]);
        $otpId = (int) $this->db->lastInsertId();

        $html = <<<HTML
<div style="font-family:Segoe UI,Arial,sans-serif;max-width:480px;margin:0 auto;padding:24px;border:1px solid #e2e8f0;border-radius:12px;">
  <h2 style="color:#0099FF;margin-top:0;">Chào mừng bạn đến với HisuESL!</h2>
  <p style="font-size:15px;color:#334155;">Mã xác thực OTP của bạn là:</p>
  <div style="font-size:32px;font-weight:700;letter-spacing:6px;color:#0099FF;background:#EBF5FF;padding:14px 20px;border-radius:10px;text-align:center;margin:16px 0;">{$otp}</div>
  <p style="font-size:14px;color:#475569;">Mã có hiệu lực trong <strong>5 phút</strong> và tối đa 5 lần nhập sai. Vui lòng không chia sẻ mã này cho bất kỳ ai.</p>
</div>
HTML;

        try {
            SmtpMailer::sendHtml($email, 'Mã xác thực tài khoản HisuESL', $html);
        } catch (Throwable $e) {
            if ($otpId > 0) {
                $this->db->prepare('DELETE FROM otp_codes WHERE id = ?')->execute([$otpId]);
            }
            throw $e;
        }

        return [
            'success' => true,
            'expires_in' => self::TTL_SECONDS,
            'resend_cooldown' => $cooldown,
            'message' => 'Mã OTP đã được gửi tới email của bạn.',
        ];
    }

    public function verify(string $rawEmail, string $rawCode): array {
        $email = strtolower(trim($rawEmail));
        $code = trim($rawCode);
        if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
            throw new InvalidArgumentException('Địa chỉ email không hợp lệ.');
        }
        if (!preg_match('/^\d{6}$/', $code)) {
            throw new InvalidArgumentException('Mã OTP phải gồm đúng 6 chữ số.');
        }

        RateLimiter::check($this->db, 'otp_verify_ip:' . RateLimiter::clientIp(), 20, 900);

        $this->db->beginTransaction();
        try {
            $stmt = $this->db->prepare('SELECT id, code_hash, attempts, TIMESTAMPDIFF(SECOND, NOW(), expires_at) AS remaining_sec
                FROM otp_codes
                WHERE email = ? AND used_at IS NULL
                ORDER BY id DESC LIMIT 1 FOR UPDATE');
            $stmt->execute([$email]);
            $row = $stmt->fetch();

            if (!$row) {
                $this->db->commit();
                throw new RuntimeException('Không tìm thấy mã OTP hợp lệ. Vui lòng yêu cầu gửi lại mã.', 400);
            }
            if ((int) $row['remaining_sec'] <= 0) {
                $this->db->prepare('UPDATE otp_codes SET used_at = NOW() WHERE id = ?')->execute([$row['id']]);
                $this->db->commit();
                throw new RuntimeException('Mã OTP đã hết hạn. Vui lòng nhấn "Gửi lại mã".', 400);
            }
            if ((int) $row['attempts'] >= self::MAX_ATTEMPTS) {
                $this->db->prepare('UPDATE otp_codes SET used_at = NOW() WHERE id = ?')->execute([$row['id']]);
                $this->db->commit();
                throw new RuntimeException('Bạn đã nhập sai quá số lần cho phép. Vui lòng yêu cầu mã OTP mới.', 400);
            }

            if (!password_verify($code, (string) $row['code_hash'])) {
                $nextAttempts = (int) $row['attempts'] + 1;
                if ($nextAttempts >= self::MAX_ATTEMPTS) {
                    $this->db->prepare('UPDATE otp_codes SET attempts = ?, used_at = NOW() WHERE id = ?')
                        ->execute([$nextAttempts, $row['id']]);
                } else {
                    $this->db->prepare('UPDATE otp_codes SET attempts = ? WHERE id = ?')
                        ->execute([$nextAttempts, $row['id']]);
                }
                $this->db->commit();
                $remaining = max(0, self::MAX_ATTEMPTS - $nextAttempts);
                throw new RuntimeException(
                    $remaining > 0
                        ? "Mã OTP không chính xác. Còn {$remaining} lần thử."
                        : 'Bạn đã nhập sai quá 5 lần. Vui lòng yêu cầu mã OTP mới.',
                    400
                );
            }

            $this->db->prepare('UPDATE otp_codes SET used_at = NOW() WHERE id = ?')->execute([$row['id']]);
            $this->db->commit();

            return [
                'verified' => true,
                'message' => 'Xác thực OTP thành công.',
            ];
        } catch (Throwable $e) {
            if ($this->db->inTransaction()) $this->db->rollBack();
            throw $e;
        }
    }
}
