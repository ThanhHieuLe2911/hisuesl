/// Canonical codes for storage/API; old Vietnamese profile labels still parse.
abstract final class CefrLevel {
  static const codes = ['A1', 'A2', 'B1', 'B2'];
  static const labels = {
    'A1': 'Cơ bản (A1)',
    'A2': 'Sơ cấp (A2)',
    'B1': 'Trung cấp (B1)',
    'B2': 'Trung cấp trên (B2)',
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

  static List<String> reviewLevels(String current) =>
      codes.take(codes.indexOf(require(current)) + 1).toList();
}
