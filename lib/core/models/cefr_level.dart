/// Canonical codes for storage/API; old Vietnamese profile labels still parse.
abstract final class CefrLevel {
  static const codes = ['A1', 'A2', 'B1', 'B2'];
  static const labels = {
    'A1': 'Cơ bản (A1)',
    'A2': 'Sơ cấp (A2)',
    'B1': 'Trung cấp (B1)',
    'B2': 'Trung cấp trên (B2)',
  };

  /// Concise Vietnamese Can-do descriptions displayed on Onboarding & Level switcher.
  static const descriptions = {
    'A1':
        'Bắt đầu từ cơ bản: chào hỏi, từ vựng quen thuộc và mẫu câu giao tiếp ngắn hằng ngày.',
    'A2':
        'Giao tiếp tình huống đời sống: mua sắm, thời tiết, công việc và đặt câu hoàn chỉnh.',
    'B1':
        'Tự tin trao đổi học tập, du lịch, nêu ý kiến cá nhân và đọc hiểu văn bản phổ thông.',
    'B2':
        'Sử dụng tiếng Anh linh hoạt, diễn đạt lập luận sắc nét và mở rộng từ vựng học thuật.',
  };

  /// Bonus reward points granted once when completing 100% quizzes of a CEFR band.
  static const chestBonusPoints = {
    'A1': 300,
    'A2': 500,
    'B1': 700,
    'B2': 1000,
  };

  static String? parse(Object? value) {
    if (value is! String) return null;
    final text = value.trim().toUpperCase();
    if (codes.contains(text)) return text;
    final match = RegExp(r'\((A1|A2|B1|B2)\)$').firstMatch(text);
    return match?.group(1);
  }

  static String require(Object? value) {
    final level = parse(value);
    if (level == null) throw const FormatException('Cần chọn trình độ A1–B2.');
    return level;
  }

  static String labelOf(String code) =>
      labels[parse(code)] ?? code;

  static String? nextLevel(String current) {
    final idx = codes.indexOf(require(current));
    if (idx < 0 || idx >= codes.length - 1) return null;
    return codes[idx + 1];
  }

  static int bonusForChest(String code) =>
      chestBonusPoints[parse(code)] ?? 300;

  static List<String> reviewLevels(String current) =>
      codes.take(codes.indexOf(require(current)) + 1).toList();
}
