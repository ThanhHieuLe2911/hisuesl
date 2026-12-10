import 'dart:math' as math;
import 'package:hisuesl/features/learn/models/vocab_model.dart';
import '../models/speaking_models.dart';

/// Bộ đánh giá phát âm tiếng Anh thuần Dart:
/// - Chuẩn hóa chữ hoa/thường, dấu câu, số đếm (0–20) và dạng rút gọn (I'm ↔ I am).
/// - Căn chỉnh từng từ bằng quy hoạch động (DP alignment) kết hợp độ tương đồng ký tự
///   Levenshtein để tô màu xanh/đỏ chính xác ngay cả khi người học bỏ sót 1 từ.
class PronunciationEvaluator {
  static const Map<String, List<String>> _contractions = {
    "i'm": ['i', 'am'],
    "you're": ['you', 'are'],
    "we're": ['we', 'are'],
    "they're": ['they', 'are'],
    "he's": ['he', 'is'],
    "she's": ['she', 'is'],
    "it's": ['it', 'is'],
    "that's": ['that', 'is'],
    "what's": ['what', 'is'],
    "where's": ['where', 'is'],
    "who's": ['who', 'is'],
    "there's": ['there', 'is'],
    "here's": ['here', 'is'],
    "let's": ['let', 'us'],
    "don't": ['do', 'not'],
    "doesn't": ['does', 'not'],
    "didn't": ['did', 'not'],
    "isn't": ['is', 'not'],
    "aren't": ['are', 'not'],
    "wasn't": ['was', 'not'],
    "weren't": ['were', 'not'],
    "haven't": ['have', 'not'],
    "hasn't": ['has', 'not'],
    "hadn't": ['had', 'not'],
    "can't": ['cannot'],
    "cannot": ['cannot'],
    "won't": ['will', 'not'],
    "wouldn't": ['would', 'not'],
    "couldn't": ['could', 'not'],
    "shouldn't": ['should', 'not'],
    "i've": ['i', 'have'],
    "you've": ['you', 'have'],
    "we've": ['we', 'have'],
    "they've": ['they', 'have'],
    "i'll": ['i', 'will'],
    "you'll": ['you', 'will'],
    "he'll": ['he', 'will'],
    "she'll": ['she', 'will'],
    "we'll": ['we', 'will'],
    "they'll": ['they', 'will'],
    "i'd": ['i', 'would'],
    "you'd": ['you', 'would'],
    "he'd": ['he', 'would'],
    "she'd": ['she', 'would'],
    "we'd": ['we', 'would'],
    "they'd": ['they', 'would'],
  };

  static const Map<String, String> _numberWords = {
    '0': 'zero',
    '1': 'one',
    '2': 'two',
    '3': 'three',
    '4': 'four',
    '5': 'five',
    '6': 'six',
    '7': 'seven',
    '8': 'eight',
    '9': 'nine',
    '10': 'ten',
    '11': 'eleven',
    '12': 'twelve',
    '13': 'thirteen',
    '14': 'fourteen',
    '15': 'fifteen',
    '16': 'sixteen',
    '17': 'seventeen',
    '18': 'eighteen',
    '19': 'nineteen',
    '20': 'twenty',
  };

  /// Khoảng cách chỉnh sửa Levenshtein giữa 2 chuỗi đã chuẩn hóa.
  static int levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final int m = a.length;
    final int n = b.length;
    var prev = List<int>.generate(n + 1, (j) => j);
    var curr = List<int>.filled(n + 1, 0);

    for (int i = 1; i <= m; i++) {
      curr[0] = i;
      final int aCode = a.codeUnitAt(i - 1);
      for (int j = 1; j <= n; j++) {
        final int cost = aCode == b.codeUnitAt(j - 1) ? 0 : 1;
        curr[j] = math.min(
          math.min(prev[j] + 1, curr[j - 1] + 1),
          prev[j - 1] + cost,
        );
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[n];
  }

  /// Độ tương đồng ký tự chuẩn hóa trong [0.0, 1.0].
  static double charSimilarity(String a, String b) {
    if (a.isEmpty && b.isEmpty) return 1.0;
    if (a.isEmpty || b.isEmpty) return 0.0;
    final int maxLen = math.max(a.length, b.length);
    return (1.0 - levenshtein(a, b) / maxLen).clamp(0.0, 1.0);
  }

  /// Tách chuỗi thành các từ chuẩn hóa (giữ nguyên mở rộng viết tắt & số).
  static List<String> normalizeToSubWords(String input) {
    final cleaned = input
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('-', ' ');

    final rawTokens = cleaned
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(RegExp(r"^[^a-z0-9']+|[^a-z0-9']+$"), ''))
        .where((t) => t.isNotEmpty);

    final out = <String>[];
    for (final token in rawTokens) {
      if (token == 'can' && out.isNotEmpty) {
        out.add(token);
        continue;
      }
      if (_contractions.containsKey(token)) {
        out.addAll(_contractions[token]!);
      } else {
        final stripped = token.replaceAll("'", '');
        if (stripped.isEmpty) continue;
        if (_numberWords.containsKey(stripped)) {
          out.add(_numberWords[stripped]!);
        } else {
          out.add(stripped);
        }
      }
    }

    // Chuẩn hóa cặp "can" + "not" thành "cannot" để khớp "can't".
    final merged = <String>[];
    for (int i = 0; i < out.length; i++) {
      if (i + 1 < out.length && out[i] == 'can' && out[i + 1] == 'not') {
        merged.add('cannot');
        i++;
      } else {
        merged.add(out[i]);
      }
    }
    return merged;
  }

  static bool _isSubWordMatch(String expected, String spoken, double sim) {
    if (expected == spoken) return true;
    // Từ ngắn (<= 3 ký tự như "is", "to", "me") yêu cầu khớp chính xác để tránh nhận nhầm.
    if (expected.length <= 3) return false;
    return sim >= 0.75;
  }

  /// Đánh giá lượt đọc so với câu/từ mẫu [targetText].
  static PronunciationEvaluation evaluate({
    required String targetText,
    required String spokenText,
    double passThreshold = PronunciationEvaluation.defaultPassThreshold,
  }) {
    final displayTokens = targetText
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.trim().isNotEmpty)
        .toList();

    if (displayTokens.isEmpty) {
      return PronunciationEvaluation(
        targetText: targetText,
        spokenText: spokenText,
        score: 0.0,
        passed: false,
        wordResults: const [],
        matchedWords: 0,
        totalWords: 0,
      );
    }

    // Ánh xạ mỗi displayToken sang danh sách sub-words tương ứng (ví dụ "don't" -> ["do", "not"]).
    final expectedSubWords = <String>[];
    final tokenToSubIndices = <List<int>>[];
    for (final token in displayTokens) {
      final subs = normalizeToSubWords(token);
      final indices = <int>[];
      for (final s in subs) {
        indices.add(expectedSubWords.length);
        expectedSubWords.add(s);
      }
      tokenToSubIndices.add(indices);
    }

    final spokenSubWords = normalizeToSubWords(spokenText);

    if (spokenSubWords.isEmpty || expectedSubWords.isEmpty) {
      return PronunciationEvaluation(
        targetText: targetText,
        spokenText: spokenText,
        score: 0.0,
        passed: false,
        wordResults: displayTokens
            .map(
              (t) => WordMatchResult(
                expectedWord: t,
                normalizedExpected: normalizeToSubWords(t).join(' '),
                matchedSpoken: null,
                isMatched: false,
                similarity: 0.0,
              ),
            )
            .toList(),
        matchedWords: 0,
        totalWords: displayTokens.length,
      );
    }

    // Quy hoạch động căn chỉnh expectedSubWords[0..m-1] với spokenSubWords[0..n-1]
    // để tối đa hóa tổng độ tương đồng từng từ khớp.
    final int m = expectedSubWords.length;
    final int n = spokenSubWords.length;
    final dp = List.generate(m + 1, (_) => List<double>.filled(n + 1, 0.0));
    // 1 = match (i-1, j-1), 2 = skip expected (i-1, j), 3 = skip spoken (i, j-1)
    final dir = List.generate(m + 1, (_) => List<int>.filled(n + 1, 0));

    for (int i = 1; i <= m; i++) {
      for (int j = 1; j <= n; j++) {
        final exp = expectedSubWords[i - 1];
        final spk = spokenSubWords[j - 1];
        final sim = charSimilarity(exp, spk);
        final matchCredit = _isSubWordMatch(exp, spk, sim) ? sim : 0.0;

        final diag = dp[i - 1][j - 1] + matchCredit;
        final up = dp[i - 1][j];
        final left = dp[i][j - 1];

        if (matchCredit > 0 && diag >= up && diag >= left) {
          dp[i][j] = diag;
          dir[i][j] = 1;
        } else if (up >= left) {
          dp[i][j] = up;
          dir[i][j] = 2;
        } else {
          dp[i][j] = left;
          dir[i][j] = 3;
        }
      }
    }

    // Truy vết kết quả căn chỉnh cho từng sub-word kỳ vọng.
    final subMatched = List<bool>.filled(m, false);
    final subSim = List<double>.filled(m, 0.0);
    final subSpoken = List<String?>.filled(m, null);

    int i = m;
    int j = n;
    while (i > 0 && j > 0) {
      if (dir[i][j] == 1) {
        final exp = expectedSubWords[i - 1];
        final spk = spokenSubWords[j - 1];
        final sim = charSimilarity(exp, spk);
        subMatched[i - 1] = true;
        subSim[i - 1] = sim;
        subSpoken[i - 1] = spk;
        i--;
        j--;
      } else if (dir[i][j] == 2) {
        i--;
      } else {
        j--;
      }
    }

    // Gộp ngược lại theo từng từ gốc hiển thị trên giao diện.
    final wordResults = <WordMatchResult>[];
    double sumTokenSim = 0.0;
    int matchedCount = 0;

    for (int tIdx = 0; tIdx < displayTokens.length; tIdx++) {
      final token = displayTokens[tIdx];
      final subIndices = tokenToSubIndices[tIdx];
      if (subIndices.isEmpty) {
        wordResults.add(WordMatchResult(
          expectedWord: token,
          normalizedExpected: '',
          matchedSpoken: null,
          isMatched: true,
          similarity: 1.0,
        ));
        sumTokenSim += 1.0;
        matchedCount++;
        continue;
      }

      double avgSim = 0.0;
      bool allMatched = true;
      final matchedPieces = <String>[];
      for (final sIdx in subIndices) {
        avgSim += subSim[sIdx];
        if (!subMatched[sIdx]) {
          allMatched = false;
        } else if (subSpoken[sIdx] != null) {
          matchedPieces.add(subSpoken[sIdx]!);
        }
      }
      avgSim /= subIndices.length;

      // Trường hợp câu chỉ có 1 từ nhưng phát âm gần đúng (chưa đủ 0.75 cho cờ xanh),
      // vẫn tính độ tương đồng ký tự để hiển thị % công bằng thay vì 0%.
      if (!allMatched && displayTokens.length == 1 && spokenSubWords.length == 1) {
        avgSim = charSimilarity(expectedSubWords.first, spokenSubWords.first);
      }

      final bool isMatched = allMatched || avgSim >= 0.75;
      if (isMatched) matchedCount++;
      sumTokenSim += avgSim;

      wordResults.add(WordMatchResult(
        expectedWord: token,
        normalizedExpected:
            subIndices.map((s) => expectedSubWords[s]).join(' '),
        matchedSpoken: matchedPieces.isEmpty ? null : matchedPieces.join(' '),
        isMatched: isMatched,
        similarity: avgSim.clamp(0.0, 1.0),
      ));
    }

    double score = (sumTokenSim / displayTokens.length).clamp(0.0, 1.0);

    // Nếu người học chỉ cần đọc 1 từ đơn, lấy mức cao hơn giữa wordScore và charSimilarity
    // so với bản ghép toàn chuỗi (phòng khi máy tách 1 từ ghép thành 2 từ như "birth day").
    if (displayTokens.length == 1) {
      final expJoined = expectedSubWords.join('');
      final spkJoined = spokenSubWords.join('');
      final joinedSim = charSimilarity(expJoined, spkJoined);
      if (joinedSim > score) {
        score = joinedSim;
        if (joinedSim >= passThreshold && !wordResults.first.isMatched) {
          wordResults[0] = WordMatchResult(
            expectedWord: wordResults.first.expectedWord,
            normalizedExpected: wordResults.first.normalizedExpected,
            matchedSpoken: spokenText.trim(),
            isMatched: true,
            similarity: joinedSim,
          );
          matchedCount = 1;
        }
      }
    }

    // Phạt nhẹ nếu người học đọc dư quá nhiều từ không liên quan (tránh gian lận đọc cả danh sách).
    final int allowedMaxWords = math.max(m * 2 + 2, 5);
    if (n > allowedMaxWords) {
      final double penalty = ((n - allowedMaxWords) * 0.05).clamp(0.0, 0.35);
      score = (score - penalty).clamp(0.0, 1.0);
    }

    return PronunciationEvaluation(
      targetText: targetText,
      spokenText: spokenText.trim(),
      score: score,
      passed: score >= passThreshold,
      wordResults: wordResults,
      matchedWords: matchedCount,
      totalWords: displayTokens.length,
    );
  }

  /// Tạo tối đa [maxCount] thử thách luyện nói từ danh sách từ vựng của Unit/CEFR.
  /// Ưu tiên 1 câu ví dụ ngắn gọn (3–12 từ) + 1 từ vựng trọng tâm có IPA chuẩn.
  static List<SpeakingChallenge> buildChallengesFromVocab(
    List<VocabModel> vocabList, {
    int maxCount = 2,
    math.Random? random,
  }) {
    if (vocabList.isEmpty || maxCount <= 0) return const [];

    final shuffled = List<VocabModel>.from(vocabList);
    shuffled.shuffle(random);

    final challenges = <SpeakingChallenge>[];
    final usedIds = <String>{};

    // 1. Ưu tiên chọn 1 câu ví dụ tự nhiên, độ dài vừa phải (3–12 từ).
    for (final v in shuffled) {
      if (challenges.length >= maxCount) break;
      final sentence = v.exampleSentence.trim();
      final words = sentence
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      final isClean = words.length >= 3 &&
          words.length <= 12 &&
          !sentence.contains('___') &&
          !sentence.contains('/') &&
          RegExp(r'^[A-Za-z0-9\s,\.\?!’\x27\-]+$').hasMatch(sentence);

      if (isClean) {
        usedIds.add(v.id);
        challenges.add(SpeakingChallenge(
          id: 'ss_${v.id}',
          vocabId: v.id,
          targetText: sentence,
          pronunciation:
              v.pronunciation.trim().isEmpty ? null : v.pronunciation.trim(),
          meaning: '${v.word} — ${v.meaning}',
          focusWord: v.word,
          isSentence: true,
        ));
        break;
      }
    }

    // 2. Chọn thêm từ vựng (hoặc câu ví dụ thứ 2) chưa trùng để đủ [maxCount].
    for (final v in shuffled) {
      if (challenges.length >= maxCount) break;
      if (usedIds.contains(v.id)) continue;
      final word = v.word.trim();
      if (word.isEmpty || word.contains('/')) continue;

      usedIds.add(v.id);
      challenges.add(SpeakingChallenge(
        id: 'sw_${v.id}',
        vocabId: v.id,
        targetText: word,
        pronunciation:
            v.pronunciation.trim().isEmpty ? null : v.pronunciation.trim(),
        meaning: v.meaning.trim().isEmpty ? null : v.meaning.trim(),
        focusWord: word,
        isSentence: false,
      ));
    }

    return challenges;
  }
}
