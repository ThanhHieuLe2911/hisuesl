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
                'finish_reason' => 'STOP',
                'truncated' => false,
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
                return array_merge($doneMeta, [
                    'text' => $res['text'],
                    'model' => $model,
                    'finish_reason' => $res['finish_reason'] ?? 'STOP',
                    'truncated' => (bool) ($res['truncated'] ?? false),
                ]);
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

        // Disable PHP output buffering & extend script execution limit for long SSE replies
        @set_time_limit(90);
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
            $emit(array_merge($doneMeta, [
                'done' => true,
                'model' => 'mock-gemini',
                'finish_reason' => 'STOP',
                'truncated' => false,
            ]));
            return;
        }

        $apiKey = envValue('GEMINI_API_KEY');
        if ($apiKey === '') {
            $emit(['error' => 'Chưa cấu hình GEMINI_API_KEY trên máy chủ.']);
            return;
        }

        $models = self::candidateModels();
        $lastError = 'Không kết nối được với Gemini AI. Vui lòng thử lại sau.';
        $emittedAny = false;

        foreach ($models as $model) {
            $streamed = self::callStream($apiKey, $model, $payload, $emit);
            if (!empty($streamed['emitted'])) {
                $emittedAny = true;
            }
            if ($streamed['ok']) {
                $emit(array_merge($doneMeta, [
                    'done' => true,
                    'model' => $model,
                    'finish_reason' => $streamed['finish_reason'] ?? 'STOP',
                    'truncated' => (bool) ($streamed['truncated'] ?? false),
                ]));
                return;
            }
            $lastError = $streamed['error'];
            // If chunks were already emitted to client, do not retry another model mid-message
            if ($streamed['emitted'] || !in_array($streamed['http_code'], [0, 404, 429, 500, 502, 503, 504], true)) {
                break;
            }
        }

        $errorPayload = ['error' => $lastError];
        if ($emittedAny) {
            $errorPayload['partial'] = true;
        }
        $emit($errorPayload);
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
            CURLOPT_CONNECTTIMEOUT => 10,
            CURLOPT_TIMEOUT => 45,
            CURLOPT_LOW_SPEED_LIMIT => 1,
            CURLOPT_LOW_SPEED_TIME => 25,
        ]);
        $raw = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $curlErrno = curl_errno($ch);
        $curlErr = curl_error($ch);
        curl_close($ch);

        if ($raw === false || $curlErrno !== 0 || $code === 0) {
            error_log("GeminiProxy generate curl error ($model, errno $curlErrno): $curlErr");
            return ['ok' => false, 'http_code' => 0, 'error' => 'Kết nối tới Gemini AI bị gián đoạn.'];
        }
        $json = json_decode($raw, true);
        if ($code !== 200 || !is_array($json)) {
            $msg = (string) ($json['error']['message'] ?? "HTTP $code");
            error_log("GeminiProxy generate error ($model HTTP $code): $msg");
            return ['ok' => false, 'http_code' => $code, 'error' => $code === 429 ? 'AI đang bận, vui lòng thử lại sau ít giây.' : 'Không nhận được phản hồi từ Gemini AI.'];
        }
        $text = self::extractText($json);
        $finishReason = self::extractFinishReason($json);
        if ($text === '') {
            if ($finishReason !== null) {
                error_log("GeminiProxy generate empty text ($model, finishReason=$finishReason)");
            }
            $emptyErr = $finishReason === 'SAFETY'
                ? 'Nội dung này không phù hợp để Hisubot phản hồi. Bạn hãy hỏi câu khác về tiếng Anh nhé!'
                : 'Gemini không trả về nội dung phù hợp.';
            return ['ok' => false, 'http_code' => $finishReason === 'SAFETY' ? 400 : 502, 'error' => $emptyErr];
        }
        if ($finishReason !== null && $finishReason !== 'STOP') {
            error_log("GeminiProxy generate non-STOP finishReason ($model): $finishReason");
        }
        return [
            'ok' => true,
            'http_code' => 200,
            'text' => $text,
            'finish_reason' => $finishReason ?? 'STOP',
            'truncated' => $finishReason === 'MAX_TOKENS',
        ];
    }

    private static function callStream(string $apiKey, string $model, array $payload, callable $emit): array {
        $url = self::BASE_URL . rawurlencode($model) . ':streamGenerateContent?alt=sse';
        $buffer = '';
        $rawError = '';
        $emitted = false;
        $statusCode = 0;
        $finishReason = null;

        $processLine = static function (string $rawLine) use (&$emitted, &$finishReason, $emit): void {
            $parsed = self::parseSseLine($rawLine);
            if ($parsed === null) {
                return;
            }
            if ($parsed['finish_reason'] !== null) {
                $finishReason = $parsed['finish_reason'];
            }
            if ($parsed['text'] !== '') {
                $emitted = true;
                $emit(['text' => $parsed['text']]);
            }
        };

        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_HTTPHEADER => ['Content-Type: application/json', 'x-goog-api-key: ' . $apiKey],
            CURLOPT_POSTFIELDS => json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR),
            CURLOPT_CONNECTTIMEOUT => 10,
            CURLOPT_TIMEOUT => 60,
            CURLOPT_LOW_SPEED_LIMIT => 1,
            CURLOPT_LOW_SPEED_TIME => 25,
            CURLOPT_HEADERFUNCTION => static function ($ch, $headerLine) use (&$statusCode) {
                if (preg_match('/^HTTP\/\S+\s+(\d{3})/', $headerLine, $m)) {
                    $statusCode = (int) $m[1];
                }
                return strlen($headerLine);
            },
            CURLOPT_WRITEFUNCTION => static function ($ch, $chunk) use (&$buffer, &$rawError, &$statusCode, $processLine) {
                if ($statusCode !== 200) {
                    if (strlen($rawError) < 4096) $rawError .= $chunk;
                    return strlen($chunk);
                }
                $buffer .= $chunk;
                while (($pos = strpos($buffer, "\n")) !== false) {
                    $line = substr($buffer, 0, $pos);
                    $buffer = substr($buffer, $pos + 1);
                    $processLine($line);
                }
                return strlen($chunk);
            },
        ]);

        $execOk = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $curlErrno = curl_errno($ch);
        $curlErr = curl_error($ch);
        curl_close($ch);

        // Flush any trailing SSE line that didn't end with a newline
        if ($statusCode === 200 && trim($buffer) !== '') {
            $processLine($buffer);
            $buffer = '';
        }

        if ($execOk !== false && $curlErrno === 0 && $code === 200 && $emitted) {
            if ($finishReason !== null && $finishReason !== 'STOP') {
                error_log("GeminiProxy stream non-STOP finishReason ($model): $finishReason");
            }
            return [
                'ok' => true,
                'http_code' => 200,
                'emitted' => true,
                'finish_reason' => $finishReason ?? 'STOP',
                'truncated' => $finishReason === 'MAX_TOKENS',
                'error' => '',
            ];
        }

        error_log("GeminiProxy stream error ($model HTTP $code, errno $curlErrno, finish=" . ($finishReason ?? 'none') . "): $curlErr " . substr($rawError, 0, 300));
        if ($code === 429) {
            $errMsg = 'AI đang bận, vui lòng thử lại sau ít giây.';
        } elseif ($emitted && ($execOk === false || $curlErrno !== 0)) {
            $errMsg = 'Kết nối tới Gemini AI bị gián đoạn giữa chừng.';
        } elseif (!$emitted && $finishReason === 'SAFETY') {
            $errMsg = 'Nội dung này không phù hợp để Hisubot phản hồi. Bạn hãy hỏi câu khác về tiếng Anh nhé!';
        } else {
            $errMsg = 'Không thể nhận phản hồi từ Gemini AI.';
        }

        return [
            'ok' => false,
            'http_code' => ($curlErrno !== 0) ? 0 : (($finishReason === 'SAFETY' && !$emitted) ? 400 : $code),
            'emitted' => $emitted,
            'finish_reason' => $finishReason,
            'truncated' => false,
            'error' => $errMsg,
        ];
    }

    /**
     * Parses a single SSE `data: {...}` line from Gemini streamGenerateContent.
     * Returns null for comments, blank lines, `[DONE]`, or invalid JSON.
     */
    public static function parseSseLine(string $rawLine): ?array {
        $line = trim($rawLine);
        if (!str_starts_with($line, 'data:')) {
            return null;
        }
        $data = trim(substr($line, 5));
        if ($data === '' || $data === '[DONE]') {
            return null;
        }
        $json = json_decode($data, true);
        if (!is_array($json)) {
            return null;
        }
        return [
            'text' => self::extractText($json),
            'finish_reason' => self::extractFinishReason($json),
        ];
    }

    public static function extractFinishReason(array $json): ?string {
        $reason = $json['candidates'][0]['finishReason'] ?? null;
        if (!is_string($reason)) {
            return null;
        }
        $reason = strtoupper(trim($reason));
        return $reason === '' ? null : $reason;
    }

    public static function extractText(array $json): string {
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
