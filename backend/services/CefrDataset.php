<?php
require_once __DIR__ . '/ContentRules.php';

final class CefrDataset {
    public static function load(): array {
        $references = json_decode(file_get_contents(__DIR__ . '/../data/cefr_references.json'), true, 512, JSON_THROW_ON_ERROR);
        $vocabularies = []; $groups = [];
        foreach (file(__DIR__ . '/../data/cefr_vocabulary.tsv', FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) as $line) {
            if (str_starts_with($line, '#')) continue;
            $cells = explode('|', $line);
            if (count($cells) !== 6) throw new RuntimeException('Invalid seed row.');
            [$unit, $level, $word, $type, $meaning, $example] = $cells;
            $ref = $references[strtolower($word) . '|' . $type] ?? null;
            if (!$ref || $ref['level'] !== $level || !str_starts_with($ref['source'], 'Oxford ')) throw new RuntimeException('Missing Oxford reference: ' . $word);
            $row = ContentRules::vocabulary(['unit_id' => $unit, 'cefr_level' => $level,
                'word' => $word, 'meaning' => $meaning, 'type' => $type, 'example_sentence' => $example]);
            $row = ['id' => 'cv' . substr(hash('sha256', "$unit|$word|$type"), 0, 16)] + $row;
            $vocabularies[] = $row;
            $groups[$unit][$level][] = $row;
        }
        $questions = [];
        foreach ($groups as $unit => $levels) {
            foreach (ContentRules::CEFR_LEVELS as $level) {
                $words = $levels[$level] ?? [];
                if (count($words) < 15) throw new RuntimeException("Incomplete vocabulary coverage: $unit/$level");
                // These are original HisuESL exercises, not questions from Oxford.
                // Every target and distractor comes from the same topic and band.
                foreach (array_slice($words, 0, 10) as $i => $word) {
                    $type = ['multipleChoice','multipleChoice','multipleChoice','typing','typing','listening','listening','arrange','arrange','arrange'][$i];
                    $sentence = $word['example_sentence'];
                    $options = null;
                    if ($type === 'arrange') {
                        // Chunk longer sentences so the phone does not need dozens of chips.
                        $tokens = preg_split('/\s+/u', $sentence);
                        $size = count($tokens) > 12 ? 3 : 1;
                        $answer = array_map(static fn($chunk) => implode(' ', $chunk), array_chunk($tokens, $size));
                        $options = array_reverse($answer);
                        $text = 'Sắp xếp thành câu đúng. Từ trọng tâm: ' . $word['word'] . ' (' . $word['meaning'] . ').';
                    } elseif ($type === 'listening') {
                        // Current Flutter player speaks question_text and hides it.
                        $text = $sentence;
                        $answer = $sentence;
                        $options = [$sentence];
                        for ($j = 1; $j <= 3; $j++) $options[] = $words[($i + $j) % count($words)]['example_sentence'];
                    } else {
                        $pattern = '~\b' . preg_quote($word['word'], '~') . '\b~iu';
                        $blank = preg_replace($pattern, '____', $sentence, 1, $replaced);
                        if ($replaced !== 1) throw new RuntimeException('Target not found in example: ' . $word['word']);
                        $text = 'Điền từ phù hợp (' . $word['meaning'] . '): ' . $blank;
                        $answer = $word['word'];
                        if ($type === 'multipleChoice') {
                            $options = [$answer];
                            for ($j = 1; $j <= 3; $j++) $options[] = $words[($i + $j) % count($words)]['word'];
                        }
                    }
                    // Deterministic rotation avoids always placing the answer first.
                    if ($options !== null && $type !== 'arrange') {
                        $shift = ($unit + $i + array_search($level, ContentRules::CEFR_LEVELS, true)) % count($options);
                        $options = [...array_slice($options, $shift), ...array_slice($options, 0, $shift)];
                    }
                    $row = ContentRules::question(['unit_id' => $unit, 'cefr_level' => $level, 'type' => $type,
                        'question_text' => $text, 'correct_answer' => $answer, 'options' => $options]);
                    $questions[] = ['id' => "cq{$unit}_{$level}_" . ($i + 1)] + $row;
                }
            }
        }
        return ['vocabularies' => $vocabularies, 'questions' => $questions];
    }
}
