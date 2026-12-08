<?php

final class ContentRules {
    public const CEFR_LEVELS = ['A1', 'A2', 'B1', 'B2'];

    public static function cefrLevel($value): string {
        $level = strtoupper(self::text($value, 'Trình độ CEFR', 2, true));
        if (!in_array($level, self::CEFR_LEVELS, true)) throw new InvalidArgumentException('Trình độ phải là A1, A2, B1 hoặc B2.');
        return $level;
    }

    // An explicit draft value is available for existing unverified/out-of-scope
    // material. Missing levels still fail validation; learning APIs exclude NULL.
    public static function contentLevel(array $input): ?string {
        if (array_key_exists('cefr_level', $input) && ($input['cefr_level'] === null || $input['cefr_level'] === 'unclassified')) return null;
        return self::cefrLevel($input['cefr_level'] ?? '');
    }
    public const QUESTION_TYPES = [
        'multipleChoice' => 'Multiple Choice', 'typing' => 'Typing',
        'listening' => 'Listening', 'arrange' => 'Arrange',
    ];
    public const VOCAB_TYPES = [
        'noun' => 'Danh từ (noun)', 'verb' => 'Động từ (verb)',
        'verb/noun' => 'Động từ / Danh từ (verb/noun)', 'adj' => 'Tính từ (adj)',
        'adv' => 'Trạng từ (adv)', 'phrase' => 'Cụm từ / Lời chào (phrase)',
        'prep' => 'Giới từ (prep)', 'pron' => 'Đại từ (pron)',
        'conj' => 'Liên từ (conj)', 'other' => 'Khác (other)',
    ];

    public static function text($value, string $field, int $max = 0, bool $required = false): string {
        if (!is_scalar($value) && $value !== null) throw new InvalidArgumentException("$field không hợp lệ.");
        $value = trim((string) $value);
        if ($required && $value === '') throw new InvalidArgumentException("$field là bắt buộc.");
        if ($max > 0 && mb_strlen($value) > $max) throw new InvalidArgumentException("$field tối đa $max ký tự.");
        return $value;
    }

    public static function positiveId($value): int {
        $value = self::text($value, 'Unit ID');
        if (!ctype_digit($value) || (int) $value < 1 || (int) $value > 2147483647) {
            throw new InvalidArgumentException('Unit ID phải là số nguyên dương.');
        }
        return (int) $value;
    }

    public static function contentId($value): string {
        $value = self::text($value, 'ID', 20, true);
        if (!preg_match('/^[a-zA-Z0-9_-]+$/', $value)) throw new InvalidArgumentException('ID chỉ được chứa chữ, số, gạch dưới và gạch ngang.');
        return $value;
    }

    public static function questionType($value): string {
        $key = preg_replace('/[\s_-]+/', '', strtolower(self::text($value, 'Loại câu hỏi', 50, true)));
        foreach (array_keys(self::QUESTION_TYPES) as $canonical) {
            if (strtolower($canonical) === $key) return $canonical;
        }
        throw new InvalidArgumentException('Loại câu hỏi không được hỗ trợ.');
    }

    public static function topic(array $input): array {
        $color = self::text($input['color'] ?? '#4CB050', 'Màu sắc');
        if (!preg_match('/^#[a-fA-F0-9]{6}$/', $color)) throw new InvalidArgumentException('Màu sắc phải dạng HEX, ví dụ #4CB050.');
        $image = self::text($input['image_path'] ?? '', 'Image Path', 255);
        if ($image === '') $image = 'assets/icons/handshake.png';
        // Flutter displays Image.asset, so arbitrary URLs and absolute paths do not work.
        $bundled = json_decode(file_get_contents(__DIR__ . '/../data/flutter_assets.json'), true, 512, JSON_THROW_ON_ERROR);
        if (!preg_match('~^assets/(icons|images)/[a-zA-Z0-9_./-]+\.(png|jpe?g|webp|gif)$~i', $image)
            || strpos($image, '..') !== false || (!is_file(__DIR__ . '/../../' . $image) && !in_array($image, $bundled, true))) {
            throw new InvalidArgumentException('Image Path phải là ảnh có sẵn trong assets/icons hoặc assets/images của ứng dụng.');
        }
        return [
            'title' => self::text($input['title'] ?? '', 'Title', 255, true),
            'description' => self::text($input['description'] ?? '', 'Description', 16000),
            'image_path' => $image, 'color' => strtoupper($color),
        ];
    }

    public static function vocabulary(array $input): array {
        $type = strtolower(self::text($input['type'] ?? '', 'Từ loại', 50, true));
        $type = ['adjective' => 'adj', 'adverb' => 'adv', 'preposition' => 'prep', 'pronoun' => 'pron',
                 'conjunction' => 'conj', 'interjection' => 'phrase', 'interj' => 'phrase', 'exclamation' => 'phrase', 'noun/verb' => 'verb/noun'][$type] ?? $type;
        if (!isset(self::VOCAB_TYPES[$type])) throw new InvalidArgumentException('Từ loại không được hỗ trợ.');
        return [
            'unit_id' => self::positiveId($input['unit_id'] ?? ''),
            'cefr_level' => self::contentLevel($input),
            'word' => self::text($input['word'] ?? '', 'Word', 255, true),
            'meaning' => self::text($input['meaning'] ?? '', 'Meaning', 255, true),
            'pronunciation' => self::text($input['pronunciation'] ?? '', 'Pronunciation', 100),
            'type' => $type,
            'example_sentence' => self::text($input['example_sentence'] ?? '', 'Example Sentence', 16000),
        ];
    }

    private static function stringList($value, string $field): array {
        if (!is_array($value) || !array_is_list($value)) throw new InvalidArgumentException("$field phải là mảng JSON.");
        if (count($value) > 100) throw new InvalidArgumentException("$field tối đa 100 phần tử.");
        return array_map(static function ($item) use ($field) {
            if (!is_string($item)) throw new InvalidArgumentException("$field chỉ được chứa chuỗi.");
            return self::text($item, $field, 2000, true);
        }, $value);
    }

    private static function arrangeTokens(array $answer, array $options): array {
        // Old data sometimes stores "credit card" in the answer but two separate
        // chips in options. Match the sentence to the actual chips without losing distractors.
        $sentence = implode(' ', $answer);
        $counts = array_count_values($options);
        $failed = [];
        $match = static function (string $remaining, array $available, int $minimumParts) use (&$match, &$failed): ?array {
            if ($remaining === '') return $minimumParts === 0 ? [] : null;
            $key = $remaining . ':' . $minimumParts . ':' . json_encode($available);
            if (isset($failed[$key])) return null;
            foreach ($available as $option => $count) {
                $option = (string) $option;
                if ($count < 1) continue;
                if ($remaining !== $option && !str_starts_with($remaining, $option . ' ')) continue;
                $next = $available;
                $next[$option]--;
                $tail = $match(substr($remaining, strlen($option) + ($remaining === $option ? 0 : 1)), $next, max(0, $minimumParts - 1));
                if ($tail !== null) return [$option, ...$tail];
            }
            $failed[$key] = true;
            return null;
        };
        // A whole-sentence distractor must not stop the search for a valid
        // answer composed of at least two chips.
        $tokens = $match($sentence, $counts, 2);
        if ($tokens === null || count($tokens) < 2) {
            throw new InvalidArgumentException('Không ghép được đáp án arrange từ các options. Kiểm tra từ, số lần lặp và thứ tự; cho phép options nhiễu.');
        }
        return $tokens;
    }

    public static function question(array $input): array {
        $type = self::questionType($input['type'] ?? '');
        $answer = $input['correct_answer'] ?? '';
        $options = [];
        $marked = [];
        if ($type !== 'typing') {
            $raw = $input['options'] ?? '';
            if (is_string($raw)) {
                $raw = trim($raw);
                if (str_starts_with($raw, '[')) {
                    try { $raw = json_decode($raw, true, 512, JSON_THROW_ON_ERROR); }
                    catch (JsonException $e) { throw new InvalidArgumentException('Options không phải JSON hợp lệ.'); }
                } else {
                    $raw = preg_split('/\R/u', $raw);
                    $raw = array_values(array_filter(array_map('trim', $raw), static fn($v) => $v !== ''));
                    foreach ($raw as &$option) {
                        if (str_starts_with($option, '*') && $type !== 'arrange') {
                            $option = trim(substr($option, 1));
                            $marked[] = $option;
                        }
                    }
                    unset($option);
                }
            }
            $options = self::stringList($raw, 'Options');
            if (count($options) < 2) throw new InvalidArgumentException('Cần ít nhất 2 options.');
            if (count($marked) > 1) throw new InvalidArgumentException('Chỉ được đánh dấu * một đáp án đúng.');
        }
        if ($type === 'arrange') {
            if (is_string($answer)) {
                $answer = trim($answer);
                if (str_starts_with($answer, '[')) {
                    try { $answer = json_decode($answer, true, 512, JSON_THROW_ON_ERROR); }
                    catch (JsonException $e) { throw new InvalidArgumentException('Đáp án arrange không phải JSON hợp lệ.'); }
                } else {
                    $answer = preg_split('/\s+/u', $answer, -1, PREG_SPLIT_NO_EMPTY);
                }
            }
            $answer = self::arrangeTokens(self::stringList($answer, 'Đáp án arrange'), $options);
            $answer = json_encode($answer, JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR);
        } else {
            $answer = self::text($answer, 'Correct Answer', 16000);
            if ($answer === '' && count($marked) === 1) $answer = $marked[0];
            if ($answer === '') throw new InvalidArgumentException('Correct Answer là bắt buộc.');
            if ($marked && $marked[0] !== $answer) throw new InvalidArgumentException('Đáp án đánh dấu * khác với Correct Answer.');
            if ($type !== 'typing') {
                if (count(array_unique($options)) !== count($options)) throw new InvalidArgumentException('Options không được trùng nhau.');
                if (!in_array($answer, $options, true)) throw new InvalidArgumentException('Correct Answer phải trùng chính xác một option.');
            }
        }
        $explanation = self::text($input['explanation'] ?? '', 'Explanation', 16000);
        return [
            'unit_id' => self::positiveId($input['unit_id'] ?? ''), 'type' => $type,
            'cefr_level' => self::contentLevel($input),
            'question_text' => self::text($input['question_text'] ?? '', 'Question Text', 16000, true),
            'correct_answer' => $answer,
            'options' => $type === 'typing' ? null : json_encode($options, JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR),
            'explanation' => $explanation === '' ? null : $explanation,
        ];
    }

    public static function questionForApi(array $row): array {
        $row = array_replace($row, self::question($row));
        $row['options'] = $row['options'] === null ? null : json_decode($row['options'], true, 512, JSON_THROW_ON_ERROR);
        if ($row['type'] === 'arrange') $row['correct_answer'] = json_decode($row['correct_answer'], true, 512, JSON_THROW_ON_ERROR);
        return $row;
    }

    // Public quiz delivery never leaks correct_answer before grading via POST /api/quiz/check or /api/quiz/submit.
    public static function questionForPublicApi(array $row): array {
        $row = self::questionForApi($row);
        unset($row['correct_answer']);
        return $row;
    }
}
