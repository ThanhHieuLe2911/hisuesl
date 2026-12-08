<?php
require_once __DIR__ . '/../config/environment.php';

/**
 * Pure PHP SMTP client supporting SSL (465) and STARTTLS (587) for Gmail App Passwords.
 * Supports SMTP_TRANSPORT=log for isolated automated tests.
 */
final class SmtpMailer {
    public static function sendHtml(string $toEmail, string $subject, string $htmlBody): void {
        if (!filter_var($toEmail, FILTER_VALIDATE_EMAIL)) {
            throw new InvalidArgumentException('Địa chỉ email nhận không hợp lệ.');
        }

        // Test transport hook: writes message to local log file without hitting external Gmail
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

        $host = envValue('SMTP_HOST', 'smtp.gmail.com');
        $port = (int) envValue('SMTP_PORT', '465');
        $encryption = strtolower(envValue('SMTP_ENCRYPTION', 'ssl'));
        $user = envValue('SMTP_USER');
        $pass = envValue('SMTP_PASS');
        $fromName = envValue('SMTP_FROM_NAME', 'HisuESL App');

        if ($user === '' || $pass === '') {
            throw new RuntimeException('Chưa cấu hình SMTP_USER / SMTP_PASS trong backend/.env.', 500);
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
