<?php
require_once __DIR__ . '/ContentRules.php';

/**
 * Authoritative server-side English pronunciation evaluator and speaking challenge
 * resolver backed by the `vocabularies` table.
 *
 * Canonical speaking mistake IDs stored in `user_mistakes.question_id` (VARCHAR(20)):
 * - `sw_<vocab_id>` : pronounce vocabulary word
 * - `ss_<vocab_id>` : pronounce vocabulary example sentence
 *
 * Mirrors `PronunciationEvaluator` in Flutter (contraction/number normalization,
 * DP word alignment, Levenshtein similarity, 75% pass threshold) so quiz grading
 * and SRS review remain authoritative on the server without altering DB tables.
 */
final class SpeakingGradingService {
    public const DEFAULT_PASS_THRESHOLD = 0.75;

    private const CONTRACTIONS = [
        "i'm" => ['i', 'am'],
        "you're" => ['you', 'are'],
        "we're" => ['we', 'are'],
        "they're" => ['they', 'are'],
        "he's" => ['he', 'is'],
        "she's" => ['she', 'is'],
        "it's" => ['it', 'is'],
        "that's" => ['that', 'is'],
        "what's" => ['what', 'is'],
        "where's" => ['where', 'is'],
        "who's" => ['who', 'is'],
        "there's" => ['there', 'is'],
        "here's" => ['here', 'is'],
        "let's" => ['let', 'us'],
        "don't" => ['do', 'not'],
        "doesn't" => ['does', 'not'],
        "didn't" => ['did', 'not'],
        "isn't" => ['is', 'not'],
        "aren't" => ['are', 'not'],
        "wasn't" => ['was', 'not'],
        "weren't" => ['were', 'not'],
        "haven't" => ['have', 'not'],
        "hasn't" => ['has', 'not'],
        "hadn't" => ['had', 'not'],
        "can't" => ['cannot'],
        'cannot' => ['cannot'],
        "won't" => ['will', 'not'],
        "wouldn't" => ['would', 'not'],
        "couldn't" => ['could', 'not'],
        "shouldn't" => ['should', 'not'],
        "i've" => ['i', 'have'],
        "you've" => ['you', 'have'],
        "we've" => ['we', 'have'],
        "they've" => ['they', 'have'],
        "i'll" => ['i', 'will'],
        "you'll" => ['you', 'will'],
        "he'll" => ['he', 'will'],
        "she'll" => ['she', 'will'],
        "we'll" => ['we', 'will'],
        "they'll" => ['they', 'will'],
        "i'd" => ['i', 'would'],
        "you'd" => ['you', 'would'],
        "he'd" => ['he', 'would'],
        "she'd" => ['she', 'would'],
        "we'd" => ['we', 'would'],
        "they'd" => ['they', 'would'],
    ];

    private const NUMBER_WORDS = [
        '0' => 'zero', '1' => 'one', '2' => 'two', '3' => 'three', '4' => 'four',
        '5' => 'five', '6' => 'six', '7' => 'seven', '8' => 'eight', '9' => 'nine',
        '10' => 'ten', '11' => 'eleven', '12' => 'twelve', '13' => 'thirteen',
        '14' => 'fourteen', '15' => 'fifteen', '16' => 'sixteen', '17' => 'seventeen',
        '18' => 'eighteen', '19' => 'nineteen', '20' => 'twenty',
    ];

    public static function parseSpeakingId(string $id): ?array {
        $id = trim($id);
        if (!preg_match('/^(sw|ss)_([a-zA-Z0-9_-]{1,17})$/', $id, $m)) {
            return null;
        }
        return [
            'prefix' => $m[1],
            'vocab_id' => $m[2],
            'is_sentence' => $m[1] === 'ss',
        ];
    }

    public static function resolveChallenge(PDO $db, string $speakingId): ?array {
        $parsed = self::parseSpeakingId($speakingId);
        if ($parsed === null) {
            return null;
        }

        $stmt = $db->prepare('SELECT v.id, v.unit_id, v.cefr_level, v.word, v.meaning,
                v.pronunciation, v.example_sentence, t.title AS unit_title
            FROM vocabularies v
            LEFT JOIN topics t ON t.id = v.unit_id
            WHERE v.id = ?
            LIMIT 1');
        $stmt->execute([$parsed['vocab_id']]);
        $row = $stmt->fetch(PDO::FETCH_ASSOC);
        if (!$row) {
            return null;
        }

        return self::formatChallengeRow($row, $speakingId, $parsed['is_sentence']);
    }

    public static function formatChallengeRow(array $row, string $speakingId, bool $wantSentence): ?array {
        $word = trim((string) ($row['word'] ?? ''));
        $example = trim((string) ($row['example_sentence'] ?? ''));
        $isSentence = $wantSentence && $example !== '';
        $targetText = $isSentence ? $example : $word;
        if ($targetText === '') {
            return null;
        }

        $rawMeaning = trim((string) ($row['meaning'] ?? ''));
        $displayMeaning = $isSentence && $word !== '' && $rawMeaning !== ''
            ? "{$word} — {$rawMeaning}"
            : $rawMeaning;

        return [
            'question_id' => $speakingId,
            'vocab_id' => (string) $row['id'],
            'unit_id' => (int) $row['unit_id'],
            'unit_title' => (string) ($row['unit_title'] ?? ('Unit ' . (int) $row['unit_id'])),
            'cefr_level' => strtoupper(trim((string) ($row['cefr_level'] ?? 'A1'))),
            'is_sentence' => $isSentence,
            'target_text' => $targetText,
            'word' => $word,
            'raw_meaning' => $rawMeaning,
            'meaning' => $displayMeaning,
            'pronunciation' => trim((string) ($row['pronunciation'] ?? '')),
        ];
    }

    public static function buildExplanation(array $challenge): string {
        $word = (string) ($challenge['word'] ?? '');
        $ipa = trim((string) ($challenge['pronunciation'] ?? ''));
        $ipaText = $ipa !== '' ? " ({$ipa})" : '';
        $rawMeaning = trim((string) ($challenge['raw_meaning'] ?? ''));
        $base = $rawMeaning !== ''
            ? "\"{$word}\"{$ipaText} có nghĩa là \"{$rawMeaning}\"."
            : "Phát âm chuẩn của \"{$word}\"{$ipaText}.";
        if (!empty($challenge['is_sentence'])) {
            $base .= " Câu mẫu: \"{$challenge['target_text']}\"";
        }
        return $base;
    }

    public static function normalizeToSubWords(string $input): array {
        $cleaned = strtolower($input);
        $cleaned = str_replace(["\u{2019}", "\u{2018}", '-'], ["'", "'", ' '], $cleaned);
        $parts = preg_split('/\s+/u', trim($cleaned)) ?: [];

        $out = [];
        foreach ($parts as $raw) {
            $token = preg_replace("/^[^a-z0-9']+|[^a-z0-9']+$/", '', $raw);
            if ($token === null || $token === '') continue;

            if ($token === 'can' && !empty($out)) {
                $out[] = $token;
                continue;
            }
            if (isset(self::CONTRACTIONS[$token])) {
                foreach (self::CONTRACTIONS[$token] as $expanded) {
                    $out[] = $expanded;
                }
            } else {
                $stripped = str_replace("'", '', $token);
                if ($stripped === '') continue;
                $out[] = self::NUMBER_WORDS[$stripped] ?? $stripped;
            }
        }

        $merged = [];
        $count = count($out);
        for ($i = 0; $i < $count; $i++) {
            if ($i + 1 < $count && $out[$i] === 'can' && $out[$i + 1] === 'not') {
                $merged[] = 'cannot';
                $i++;
            } else {
                $merged[] = $out[$i];
            }
        }
        return $merged;
    }

    public static function charSimilarity(string $a, string $b): float {
        if ($a === '' && $b === '') return 1.0;
        if ($a === '' || $b === '') return 0.0;
        if ($a === $b) return 1.0;
        $maxLen = max(strlen($a), strlen($b));
        $dist = ($maxLen <= 250) ? levenshtein($a, $b) : self::levenshteinLong($a, $b);
        return max(0.0, min(1.0, 1.0 - ($dist / $maxLen)));
    }

    public static function evaluatePronunciation(
        string $targetText,
        string $spokenText,
        float $threshold = self::DEFAULT_PASS_THRESHOLD
    ): array {
        $displayTokens = array_values(array_filter(
            preg_split('/\s+/u', trim($targetText)) ?: [],
            static fn($t) => trim($t) !== ''
        ));
        if (empty($displayTokens)) {
            return ['score' => 0.0, 'percentage' => 0, 'passed' => false];
        }

        $expectedSubWords = [];
        $tokenToSubIndices = [];
        foreach ($displayTokens as $token) {
            $subs = self::normalizeToSubWords($token);
            $indices = [];
            foreach ($subs as $s) {
                $indices[] = count($expectedSubWords);
                $expectedSubWords[] = $s;
            }
            $tokenToSubIndices[] = $indices;
        }

        $spokenSubWords = self::normalizeToSubWords($spokenText);
        if (empty($spokenSubWords) || empty($expectedSubWords)) {
            return ['score' => 0.0, 'percentage' => 0, 'passed' => false];
        }

        $m = count($expectedSubWords);
        $n = count($spokenSubWords);
        $dp = array_fill(0, $m + 1, array_fill(0, $n + 1, 0.0));
        $dir = array_fill(0, $m + 1, array_fill(0, $n + 1, 0));

        for ($i = 1; $i <= $m; $i++) {
            for ($j = 1; $j <= $n; $j++) {
                $exp = $expectedSubWords[$i - 1];
                $spk = $spokenSubWords[$j - 1];
                $sim = self::charSimilarity($exp, $spk);
                $matchCredit = self::isSubWordMatch($exp, $spk, $sim) ? $sim : 0.0;

                $diag = $dp[$i - 1][$j - 1] + $matchCredit;
                $up = $dp[$i - 1][$j];
                $left = $dp[$i][$j - 1];

                if ($matchCredit > 0.0 && $diag >= $up && $diag >= $left) {
                    $dp[$i][$j] = $diag;
                    $dir[$i][$j] = 1;
                } elseif ($up >= $left) {
                    $dp[$i][$j] = $up;
                    $dir[$i][$j] = 2;
                } else {
                    $dp[$i][$j] = $left;
                    $dir[$i][$j] = 3;
                }
            }
        }

        $subMatched = array_fill(0, $m, false);
        $subSim = array_fill(0, $m, 0.0);
        $i = $m;
        $j = $n;
        while ($i > 0 && $j > 0) {
            if ($dir[$i][$j] === 1) {
                $exp = $expectedSubWords[$i - 1];
                $spk = $spokenSubWords[$j - 1];
                $subMatched[$i - 1] = true;
                $subSim[$i - 1] = self::charSimilarity($exp, $spk);
                $i--;
                $j--;
            } elseif ($dir[$i][$j] === 2) {
                $i--;
            } else {
                $j--;
            }
        }

        $sumTokenSim = 0.0;
        $tokenCount = count($displayTokens);
        for ($tIdx = 0; $tIdx < $tokenCount; $tIdx++) {
            $subIndices = $tokenToSubIndices[$tIdx];
            if (empty($subIndices)) {
                $sumTokenSim += 1.0;
                continue;
            }
            $avgSim = 0.0;
            $allMatched = true;
            foreach ($subIndices as $sIdx) {
                $avgSim += $subSim[$sIdx];
                if (!$subMatched[$sIdx]) $allMatched = false;
            }
            $avgSim /= count($subIndices);

            if (!$allMatched && $tokenCount === 1 && $n === 1) {
                $avgSim = self::charSimilarity($expectedSubWords[0], $spokenSubWords[0]);
            }
            $sumTokenSim += max(0.0, min(1.0, $avgSim));
        }

        $score = max(0.0, min(1.0, $sumTokenSim / $tokenCount));

        if ($tokenCount === 1) {
            $joinedSim = self::charSimilarity(implode('', $expectedSubWords), implode('', $spokenSubWords));
            if ($joinedSim > $score) {
                $score = $joinedSim;
            }
        }

        $allowedMaxWords = max($m * 2 + 2, 5);
        if ($n > $allowedMaxWords) {
            $penalty = min(0.35, ($n - $allowedMaxWords) * 0.05);
            $score = max(0.0, min(1.0, $score - $penalty));
        }

        $percentage = (int) max(0, min(100, round($score * 100)));
        return [
            'score' => round($score, 4),
            'percentage' => $percentage,
            'passed' => $score >= $threshold,
        ];
    }

    private static function isSubWordMatch(string $expected, string $spoken, float $sim): bool {
        if ($expected === $spoken) return true;
        if (strlen($expected) <= 3) return false;
        return $sim >= 0.75;
    }

    private static function levenshteinLong(string $a, string $b): int {
        $m = strlen($a);
        $n = strlen($b);
        $prev = range(0, $n);
        for ($i = 1; $i <= $m; $i++) {
            $curr = [$i];
            for ($j = 1; $j <= $n; $j++) {
                $cost = ($a[$i - 1] === $b[$j - 1]) ? 0 : 1;
                $curr[$j] = min($prev[$j] + 1, $curr[$j - 1] + 1, $prev[$j - 1] + $cost);
            }
            $prev = $curr;
        }
        return $prev[$n];
    }
}
