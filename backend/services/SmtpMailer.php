<?php
require_once __DIR__ . '/../config/environment.php';

/**
 * Multi-transport HTML email sender for OTP delivery:
 * 1. SMTP_TRANSPORT=log (isolated automated tests)
 * 2. Brevo HTTP API (BREVO_API_KEY) — HTTPS port 443 (works on Render Free)
 * 3. Resend HTTP API (RESEND_API_KEY) — HTTPS port 443 (works on Render Free)
 * 4. Mail Webhook / Google Apps Script (MAIL_WEBHOOK_URL) — HTTPS port 443 (zero-signup Gmail relay)
 * 5. Direct SMTP SSL/STARTTLS (local XAMPP / VPS where ports 465/587 are open)
 */
final class SmtpMailer {
    public static function sendHtml(string $toEmail, string $subject, string $htmlBody): void {
        if (!filter_var($toEmail, FILTER_VALIDATE_EMAIL)) {
            throw new InvalidArgumentException('Địa chỉ email nhận không hợp lệ.');
        }

        // 1. Test transport hook: writes message to local log file without external calls
        if (envValue('SMTP_TRANSPORT') === 'log') {
            $logFile = envValue('SMTP_LOG_FILE', __DIR__ . '/../storage/smtp_test.log');
            $dir = dirname($logFile);
            if (!is_dir($dir)) @mkdir($dir, 0770, true);
            file_put_contents(
                $logFile,
                json_encode(['to' => $toEmail, 'subject' => $subject, 'html' => $htmlBody, 'at' => date('c')], JSON_UNESCAPED_UNICODE) . "\n",
                FILE_APPEND | LOCK_EX
            );
            return;
        }

        $fromName = envValue('SMTP_FROM_NAME', 'HisuESL');
        $fromEmail = envValue('MAIL_FROM_EMAIL', envValue('SMTP_USER'));

        // 2. Brevo Transactional Email API (HTTPS 443 — bypasses Render Free SMTP port block)
        $brevoKey = trim(envValue('BREVO_API_KEY'));
        if ($brevoKey !== '') {
            self::sendViaBrevo($brevoKey, $fromName, $fromEmail, $toEmail, $subject, $htmlBody);
            return;
        }

        // 3. Resend Email API (HTTPS 443 — bypasses Render Free SMTP port block)
        $resendKey = trim(envValue('RESEND_API_KEY'));
        if ($resendKey !== '') {
            self::sendViaResend($resendKey, $fromName, $fromEmail, $toEmail, $subject, $htmlBody);
            return;
        }

        // 4. HTTPS Mail Webhook / Google Apps Script Web App (HTTPS 443)
        $webhookUrl = trim(envValue('MAIL_WEBHOOK_URL'));
        if ($webhookUrl !== '') {
            self::sendViaWebhook($webhookUrl, trim(envValue('MAIL_WEBHOOK_SECRET')), $fromName, $toEmail, $subject, $htmlBody);
            return;
        }

        // 5. Fallback: direct SMTP socket (for local XAMPP or VPS with open ports 465/587)
        self::sendViaSmtp($toEmail, $subject, $htmlBody, $fromName);
    }

    private static function sendViaBrevo(
        string $apiKey,
        string $fromName,
        string $fromEmail,
        string $toEmail,
        string $subject,
        string $htmlBody
    ): void {
        if (!filter_var($fromEmail, FILTER_VALIDATE_EMAIL)) {
            throw new RuntimeException('Chưa cấu hình MAIL_FROM_EMAIL hợp lệ cho Brevo.', 500);
        }
        $payload = json_encode([
            'sender' => ['name' => $fromName, 'email' => $fromEmail],
            'to' => [['email' => $toEmail]],
            'subject' => $subject,
            'htmlContent' => $htmlBody,
        ], JSON_UNESCAPED_UNICODE);

        self::postJson(
            'https://api.brevo.com/v3/smtp/email',
            $payload,
            ['api-key: ' . $apiKey, 'Accept: application/json'],
            'Brevo'
        );
    }

    private static function sendViaResend(
        string $apiKey,
        string $fromName,
        string $fromEmail,
        string $toEmail,
        string $subject,
        string $htmlBody
    ): void {
        if (!filter_var($fromEmail, FILTER_VALIDATE_EMAIL)) {
            throw new RuntimeException('Chưa cấu hình MAIL_FROM_EMAIL hợp lệ cho Resend.', 500);
        }
        $payload = json_encode([
            'from' => "{$fromName} <{$fromEmail}>",
            'to' => [$toEmail],
            'subject' => $subject,
            'html' => $htmlBody,
        ], JSON_UNESCAPED_UNICODE);

        self::postJson(
            'https://api.resend.com/emails',
            $payload,
            ['Authorization: Bearer ' . $apiKey, 'Accept: application/json'],
            'Resend'
        );
    }

    private static function sendViaWebhook(
        string $url,
        string $secret,
        string $fromName,
        string $toEmail,
        string $subject,
        string $htmlBody
    ): void {
        if (!preg_match('#^https://#i', $url)) {
            throw new RuntimeException('MAIL_WEBHOOK_URL phải dùng giao thức HTTPS.', 500);
        }
        $payload = json_encode([
            'secret' => $secret,
            'from_name' => $fromName,
            'to' => $toEmail,
            'subject' => $subject,
            'html' => $htmlBody,
        ], JSON_UNESCAPED_UNICODE);

        $body = self::postJson($url, $payload, ['Accept: application/json'], 'MailWebhook', true);
        $decoded = json_decode($body, true);
        if (is_array($decoded) && array_key_exists('ok', $decoded) && $decoded['ok'] !== true) {
            error_log('HisuESL MailWebhook rejected: ' . substr($body, 0, 300));
            throw new RuntimeException('Gửi email OTP thất bại. Vui lòng thử lại sau.', 502);
        }
    }

    private static function postJson(
        string $url,
        string $jsonPayload,
        array $extraHeaders,
        string $providerName,
        bool $followRedirects = false
    ): string {
        if (!function_exists('curl_init')) {
            throw new RuntimeException('Máy chủ chưa bật tiện ích cURL để gửi email.', 500);
        }
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_POSTFIELDS => $jsonPayload,
            CURLOPT_HTTPHEADER => array_merge(['Content-Type: application/json'], $extraHeaders),
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 15,
            CURLOPT_CONNECTTIMEOUT => 10,
            CURLOPT_FOLLOWLOCATION => $followRedirects,
            CURLOPT_MAXREDIRS => 3,
            CURLOPT_SSL_VERIFYPEER => true,
        ]);
        $response = curl_exec($ch);
        $errno = curl_errno($ch);
        $errstr = curl_error($ch);
        $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($errno !== 0 || $response === false) {
            error_log("HisuESL {$providerName} HTTP error: [{$errno}] {$errstr}");
            throw new RuntimeException('Không thể kết nối máy chủ gửi email. Vui lòng thử lại sau.', 502);
        }
        if ($httpCode < 200 || $httpCode >= 300) {
            error_log("HisuESL {$providerName} failed HTTP {$httpCode}: " . substr((string) $response, 0, 300));
            throw new RuntimeException('Gửi email OTP thất bại. Vui lòng thử lại sau.', 502);
        }
        return (string) $response;
    }

    private static function sendViaSmtp(
        string $toEmail,
        string $subject,
        string $htmlBody,
        string $fromName
    ): void {
        $host = envValue('SMTP_HOST', 'smtp.gmail.com');
        $port = (int) envValue('SMTP_PORT', '465');
        $encryption = strtolower(envValue('SMTP_ENCRYPTION', 'ssl'));
        $user = envValue('SMTP_USER');
        $pass = envValue('SMTP_PASS');

        if ($user === '' || $pass === '') {
            throw new RuntimeException('Chưa cấu hình dịch vụ gửi email trên máy chủ.', 500);
        }

        $remote = ($encryption === 'ssl' ? 'ssl://' : 'tcp://') . $host . ':' . $port;
        $context = stream_context_create([
            'ssl' => [
                'verify_peer' => true,
                'verify_peer_name' => true,
                'allow_self_signed' => false,
            ],
        ]);

        $socket = @stream_socket_client($remote, $errno, $errstr, 15, STREAM_CLIENT_CONNECT, $context);
        if (!$socket) {
            error_log("HisuESL SMTP connect failed: [$errno] $errstr");
            throw new RuntimeException('Không thể kết nối máy chủ gửi email. Vui lòng thử lại sau.', 502);
        }
        stream_set_timeout($socket, 15);

        try {
            self::expect($socket, [220]);
            self::command($socket, 'EHLO hisuesl.local', [250]);

            if ($encryption === 'tls' || $encryption === 'starttls') {
                self::command($socket, 'STARTTLS', [220]);
                if (!stream_socket_enable_crypto($socket, true, STREAM_CRYPTO_METHOD_TLS_CLIENT)) {
                    throw new RuntimeException('Không thể thiết lập kết nối TLS SMTP.', 502);
                }
                self::command($socket, 'EHLO hisuesl.local', [250]);
            }

            self::command($socket, 'AUTH LOGIN', [334]);
            self::command($socket, base64_encode($user), [334]);
            self::command($socket, base64_encode($pass), [235]);

            self::command($socket, "MAIL FROM:<$user>", [250]);
            self::command($socket, "RCPT TO:<$toEmail>", [250, 251]);
            self::command($socket, 'DATA', [354]);

            $encodedSubject = '=?UTF-8?B?' . base64_encode($subject) . '?=';
            $encodedFrom = '=?UTF-8?B?' . base64_encode($fromName) . '?=';
            $headers = [
                "Date: " . date('r'),
                "From: $encodedFrom <$user>",
                "To: <$toEmail>",
                "Subject: $encodedSubject",
                "MIME-Version: 1.0",
                "Content-Type: text/html; charset=UTF-8",
                "Content-Transfer-Encoding: base64",
            ];
            $payload = implode("\r\n", $headers) . "\r\n\r\n" . chunk_split(base64_encode($htmlBody)) . "\r\n.";
            self::command($socket, $payload, [250]);
            @fwrite($socket, "QUIT\r\n");
        } finally {
            fclose($socket);
        }
    }

    private static function command($socket, string $cmd, array $expectedCodes): string {
        fwrite($socket, $cmd . "\r\n");
        return self::expect($socket, $expectedCodes);
    }

    private static function expect($socket, array $expectedCodes): string {
        $response = '';
        while (($line = fgets($socket, 1024)) !== false) {
            $response .= $line;
            if (strlen($line) < 4 || $line[3] === ' ') break;
        }
        $code = (int) substr($response, 0, 3);
        if (!in_array($code, $expectedCodes, true)) {
            error_log('HisuESL SMTP unexpected response: ' . trim($response));
            throw new RuntimeException('Gửi email OTP thất bại. Vui lòng thử lại sau.', 502);
        }
        return $response;
    }
}
