<?php
require_once __DIR__ . '/../config/environment.php';

/**
 * Server-side proxy for Google Gemini API.
 * Keeps GEMINI_API_KEY strictly on the server (backend/.env), enforces multi-turn
 * payload rules for Gemini 3.6/3.5 models, supports SSE streaming + automatic fallback.
 */
final class GeminiProxyService {
    private const BASE_URL = 'https://generativelanguage.googleapis.com/v1beta/models/';

    public static function buildPayload(string $message, array $history, string $systemPrompt, array $options = []): array {
        $maxMsgChars = max(50, (int) ($options['max_message_chars'] ?? 1500));
        $maxHistoryTurns = max(0, min(20, (int) ($options['max_history_turns'] ?? 12)));
        $maxTurnChars = max(100, (int) ($options['max_turn_chars'] ?? 800));
        $maxOutputTokens = (int) ($options['max_output_tokens'] ?? 0);

        $message = trim($message);
        if ($message === '') {
            throw new InvalidArgumentException('Vui lòng nhập nội dung tin nhắn.');
        }
        if (mb_strlen($message) > $maxMsgChars) {
            throw new InvalidArgumentException("Tin nhắn tối đa {$maxMsgChars} ký tự ở chế độ này.");
        }

        $contents = [];
        $slice = $maxHistoryTurns > 0 ? array_slice($history, -$maxHistoryTurns) : [];
        foreach ($slice as $turn) {
            if (!is_array($turn)) continue;
            $role = ($turn['role'] ?? '') === 'model' ? 'model' : 'user';
            $text = trim((string) ($turn['text'] ?? ''));
            if ($text === '') continue;
            if (mb_strlen($text) > $maxTurnChars) $text = mb_substr($text, 0, $maxTurnChars);

            // Gemini 3.6+ requires alternating roles and starting with a user turn
            if (empty($contents) && $role === 'model') continue;
            $lastIndex = count($contents) - 1;
            if ($lastIndex >= 0 && $contents[$lastIndex]['role'] === $role) {
                $contents[$lastIndex]['parts'][0]['text'] .= "\n" . $text;
            } else {
                $contents[] = ['role' => $role, 'parts' => [['text' => $text]]];
            }
        }

        // Append current user message (merging if previous turn was also user)
        $lastIndex = count($contents) - 1;
        if ($lastIndex >= 0 && $contents[$lastIndex]['role'] === 'user') {
            $contents[$lastIndex]['parts'][0]['text'] .= "\n" . $message;
        } else {
            $contents[] = ['role' => 'user', 'parts' => [['text' => $message]]];
        }

        $thinkingLevel = strtolower(trim(envValue('GEMINI_THINKING_LEVEL', 'minimal')));
        if (!in_array($thinkingLevel, ['minimal', 'low', 'medium', 'high'], true)) {
            $thinkingLevel = 'minimal';
        }
        $genConfig = [
            'thinkingConfig' => ['thinkingLevel' => $thinkingLevel],
        ];
        if ($maxOutputTokens > 0) {
            $genConfig['maxOutputTokens'] = $maxOutputTokens;
        }
        $payload = [
            'contents' => $contents,
            'generationConfig' => $genConfig,
        ];
        $systemPrompt = trim($systemPrompt);
        if ($systemPrompt !== '') {
            if (mb_strlen($systemPrompt) > 6000) $systemPrompt = mb_substr($systemPrompt, 0, 6000);
            $payload['system_instruction'] = ['parts' => [['text' => $systemPrompt]]];
        }
        return $payload;
    }

    public static function generate(string $message, array $history, string $systemPrompt, array $options = []): array {
        $payload = self::buildPayload($message, $history, $systemPrompt, $options);
        $doneMeta = is_array($options['done_meta'] ?? null) ? $options['done_meta'] : [];

        if (envValue('GEMINI_TRANSPORT') === 'mock') {
            $turns = count($payload['contents']);
            return array_merge($doneMeta, [
                'text' => "[Mock Hisubot] Đã nhận tin nhắn (ngữ cảnh {$turns} lượt): " . $message,
                'model' => 'mock-gemini',
            ]);
        }

        $apiKey = envValue('GEMINI_API_KEY');
        if ($apiKey === '') {
            throw new RuntimeException('Chưa cấu hình GEMINI_API_KEY trên máy chủ.', 500);
        }

        $models = self::candidateModels();
        $lastError = 'Không nhận được phản hồi từ Gemini AI.';
        $lastCode = 502;

        foreach ($models as $model) {
            $res = self::callGenerate($apiKey, $model, $payload);
            if ($res['ok']) {
                return array_merge($doneMeta, ['text' => $res['text'], 'model' => $model]);
            }
            $lastError = $res['error'];
            $lastCode = $res['http_code'];
            // Only fallback on transient / rate-limit / unavailable errors
            if (!in_array($res['http_code'], [0, 404, 429, 500, 502, 503, 504], true)) {
                break;
            }
        }

        throw new RuntimeException($lastError, $lastCode === 429 ? 429 : 502);
    }

    public static function stream(string $message, array $history, string $systemPrompt, array $options = []): void {
        $payload = self::buildPayload($message, $history, $systemPrompt, $options);
        $doneMeta = is_array($options['done_meta'] ?? null) ? $options['done_meta'] : [];

        // Disable PHP output buffering & flush padded SSE comment immediately so Apache/XAMPP sends HTTP 200 headers & chunks right away
        @ini_set('output_buffering', '0');
        @ini_set('zlib.output_compression', '0');
        @ini_set('implicit_flush', '1');
        while (ob_get_level() > 0) @ob_end_clean();
        header('Content-Type: text/event-stream; charset=utf-8');
        header('Cache-Control: no-cache, no-transform');
        header('Connection: keep-alive');
        header('X-Accel-Buffering: no');
        echo ': connected ' . str_repeat(' ', 2048) . "\n\n";
        if (function_exists('flush')) @flush();

        $emit = static function (array $event): void {
            echo 'data: ' . json_encode($event, JSON_UNESCAPED_UNICODE) . "\n\n";
            if (function_exists('flush')) @flush();
        };

        if (envValue('GEMINI_TRANSPORT') === 'mock') {
            $turns = count($payload['contents']);
            $emit(['text' => "[Mock Hisubot] (ngữ cảnh {$turns} lượt) "]);
            $emit(['text' => 'Xin chào! Bạn hỏi: ' . $message]);
            $emit(array_merge($doneMeta, ['done' => true, 'model' => 'mock-gemini']));
            return;
        }

        $apiKey = envValue('GEMINI_API_KEY');
        if ($apiKey === '') {
            $emit(['error' => 'Chưa cấu hình GEMINI_API_KEY trên máy chủ.']);
            return;
        }

        $models = self::candidateModels();
        $lastError = 'Không kết nối được với Gemini AI. Vui lòng thử lại sau.';

        foreach ($models as $model) {
            $streamed = self::callStream($apiKey, $model, $payload, $emit);
            if ($streamed['ok']) {
                $emit(array_merge($doneMeta, ['done' => true, 'model' => $model]));
                return;
            }
            $lastError = $streamed['error'];
            // If chunks were already emitted to client, do not retry another model mid-message
            if ($streamed['emitted'] || !in_array($streamed['http_code'], [0, 404, 429, 500, 502, 503, 504], true)) {
                break;
            }
        }

        $emit(['error' => $lastError]);
    }

    private static function candidateModels(): array {
        $primary = envValue('GEMINI_MODEL', 'gemini-3.5-flash-lite');
        $fallback = envValue('GEMINI_FALLBACK_MODEL', 'gemini-3.1-flash-lite');
        $models = [$primary];
        if ($fallback !== '' && $fallback !== $primary) $models[] = $fallback;
        return $models;
    }

    private static function callGenerate(string $apiKey, string $model, array $payload): array {
        $url = self::BASE_URL . rawurlencode($model) . ':generateContent';
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_POST => true,
            CURLOPT_HTTPHEADER => ['Content-Type: application/json', 'x-goog-api-key: ' . $apiKey],
            CURLOPT_POSTFIELDS => json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR),
            CURLOPT_CONNECTTIMEOUT => 8,
            CURLOPT_TIMEOUT => 30,
            CURLOPT_LOW_SPEED_LIMIT => 1,
            CURLOPT_LOW_SPEED_TIME => 12,
        ]);
        $raw = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $curlErr = curl_error($ch);
        curl_close($ch);

        if ($raw === false || $code === 0) {
            error_log("GeminiProxy generate curl error ($model): $curlErr");
            return ['ok' => false, 'http_code' => 0, 'error' => 'Kết nối tới Gemini AI bị gián đoạn.'];
        }
        $json = json_decode($raw, true);
        if ($code !== 200 || !is_array($json)) {
            $msg = (string) ($json['error']['message'] ?? "HTTP $code");
            error_log("GeminiProxy generate error ($model HTTP $code): $msg");
            return ['ok' => false, 'http_code' => $code, 'error' => $code === 429 ? 'AI đang bận, vui lòng thử lại sau ít giây.' : 'Không nhận được phản hồi từ Gemini AI.'];
        }
        $text = self::extractText($json);
        if ($text === '') {
            return ['ok' => false, 'http_code' => 502, 'error' => 'Gemini không trả về nội dung phù hợp.'];
        }
        return ['ok' => true, 'http_code' => 200, 'text' => $text];
    }

    private static function callStream(string $apiKey, string $model, array $payload, callable $emit): array {
        $url = self::BASE_URL . rawurlencode($model) . ':streamGenerateContent?alt=sse';
        $buffer = '';
        $rawError = '';
        $emitted = false;
        $statusCode = 0;

        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_HTTPHEADER => ['Content-Type: application/json', 'x-goog-api-key: ' . $apiKey],
            CURLOPT_POSTFIELDS => json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR),
            CURLOPT_CONNECTTIMEOUT => 8,
            CURLOPT_TIMEOUT => 35,
            CURLOPT_LOW_SPEED_LIMIT => 1,
            CURLOPT_LOW_SPEED_TIME => 12,
            CURLOPT_HEADERFUNCTION => static function ($ch, $headerLine) use (&$statusCode) {
                if (preg_match('/^HTTP\/\S+\s+(\d{3})/', $headerLine, $m)) {
                    $statusCode = (int) $m[1];
                }
                return strlen($headerLine);
            },
            CURLOPT_WRITEFUNCTION => static function ($ch, $chunk) use (&$buffer, &$rawError, &$emitted, &$statusCode, $emit) {
                if ($statusCode !== 200) {
                    if (strlen($rawError) < 4096) $rawError .= $chunk;
                    return strlen($chunk);
                }
                $buffer .= $chunk;
                while (($pos = strpos($buffer, "\n")) !== false) {
                    $line = trim(substr($buffer, 0, $pos));
                    $buffer = substr($buffer, $pos + 1);
                    if (!str_starts_with($line, 'data:')) continue;
                    $data = trim(substr($line, 5));
                    if ($data === '' || $data === '[DONE]') continue;
                    $json = json_decode($data, true);
                    if (!is_array($json)) continue;
                    $text = self::extractText($json);
                    if ($text !== '') {
                        $emitted = true;
                        $emit(['text' => $text]);
                    }
                }
                return strlen($chunk);
            },
        ]);

        curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $curlErr = curl_error($ch);
        curl_close($ch);

        if ($code === 200 && $emitted) {
            return ['ok' => true, 'http_code' => 200, 'emitted' => true, 'error' => ''];
        }
        error_log("GeminiProxy stream error ($model HTTP $code): $curlErr " . substr($rawError, 0, 300));
        return [
            'ok' => false,
            'http_code' => $code,
            'emitted' => $emitted,
            'error' => $code === 429 ? 'AI đang bận, vui lòng thử lại sau ít giây.' : 'Không thể nhận phản hồi từ Gemini AI.',
        ];
    }

    private static function extractText(array $json): string {
        $parts = $json['candidates'][0]['content']['parts'] ?? [];
        $out = '';
        foreach ($parts as $part) {
            // Skip internal thinking parts if present
            if (!empty($part['thought'])) continue;
            if (isset($part['text']) && is_string($part['text'])) {
                $out .= $part['text'];
            }
        }
        return $out;
    }
}
