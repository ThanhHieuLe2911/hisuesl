/// Detailed CEFR description and equivalent international certificate scores.
class CefrBenchmark {
  final String code;
  final String title;
  final String summary;
  final String ielts;
  final String toeic;
  final String toeflIbt;
  final String cambridge;
  final String vstep;
  final List<String> skills;

  const CefrBenchmark({
    required this.code,
    required this.title,
    required this.summary,
    required this.ielts,
    required this.toeic,
    required this.toeflIbt,
    required this.cambridge,
    required this.vstep,
    required this.skills,
  });
}

/// Canonical codes for storage/API; old Vietnamese profile labels still parse.
abstract final class CefrLevel {
  static const codes = ['A1', 'A2', 'B1', 'B2'];
  static const labels = {
    'A1': 'Cơ bản (A1)',
    'A2': 'Sơ cấp (A2)',
    'B1': 'Trung cấp (B1)',
    'B2': 'Trung cấp trên (B2)',
  };

  /// Concise Vietnamese Can-do descriptions displayed on Onboarding.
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

  /// Official CEFR equivalence benchmarks (ETS TOEIC/TOEFL, British Council IELTS,
  /// Cambridge English Scale, and Vietnam 6-level VSTEP).
  static const benchmarks = {
    'A1': CefrBenchmark(
      code: 'A1',
      title: 'Cơ bản — Beginner (A1)',
      summary:
          'Ngưỡng khởi đầu theo khung tham chiếu châu Âu CEFR, phù hợp để xây nền tảng từ vựng và mẫu câu giao tiếp đơn giản.',
      ielts: '2.0 – 3.0',
      toeic: '120 – 220 (Nghe & Đọc)',
      toeflIbt: '< 32',
      cambridge: 'Starters / Movers (YLE)',
      vstep: 'Bậc 1 / 6 (VN)',
      skills: [
        'Chào hỏi, giới thiệu bản thân và hỏi đáp thông tin cá nhân cơ bản.',
        'Nhận diện từ vựng và cụm từ quen thuộc trong đời sống hằng ngày.',
        'Giao tiếp đơn giản khi người đối thoại nói chậm và rõ ràng.',
      ],
    ),
    'A2': CefrBenchmark(
      code: 'A2',
      title: 'Sơ cấp — Elementary (A2)',
      summary:
          'Ngưỡng giao tiếp nền tảng giúp bạn xử lý các tình huống đời sống quen thuộc và đặt câu hoàn chỉnh.',
      ielts: '3.0 – 3.5',
      toeic: '225 – 545 (Nghe & Đọc)',
      toeflIbt: '32 – 41',
      cambridge: 'A2 Key (KET)',
      vstep: 'Bậc 2 / 6 (VN)',
      skills: [
        'Hiểu và giao tiếp tốt trong các chủ đề mua sắm, thời tiết, gia đình, công việc.',
        'Trao đổi thông tin trực tiếp về thói quen và các hoạt động thường nhật.',
        'Mô tả đơn giản hoàn cảnh, sở thích và nhu cầu cá nhân.',
      ],
    ),
    'B1': CefrBenchmark(
      code: 'B1',
      title: 'Trung cấp — Intermediate (B1)',
      summary:
          'Ngưỡng sử dụng tiếng Anh độc lập và cũng là chuẩn đầu ra phổ biến của nhiều trường đại học tại Việt Nam.',
      ielts: '4.0 – 5.0',
      toeic: '550 – 780 (Nghe & Đọc)',
      toeflIbt: '42 – 71',
      cambridge: 'B1 Preliminary (PET)',
      vstep: 'Bậc 3 / 6 (VN)',
      skills: [
        'Hiểu ý chính các đoạn hội thoại và văn bản phổ thông về học tập, công việc, du lịch.',
        'Tự tin xử lý hầu hết tình huống giao tiếp thực tế khi đi du lịch hoặc làm việc.',
        'Viết đoạn văn mạch lạc, nêu quan điểm, kế hoạch và giải thích lý do ngắn gọn.',
      ],
    ),
    'B2': CefrBenchmark(
      code: 'B2',
      title: 'Trung cấp trên — Upper-Intermediate (B2)',
      summary:
          'Ngưỡng tiếng Anh thành thạo, đủ năng lực làm việc trong môi trường quốc tế và tiếp cận tài liệu học thuật.',
      ielts: '5.5 – 6.5',
      toeic: '785 – 940 (Nghe & Đọc)',
      toeflIbt: '72 – 94',
      cambridge: 'B2 First (FCE)',
      vstep: 'Bậc 4 / 6 (VN)',
      skills: [
        'Đọc hiểu tốt các bài viết phức tạp, trừu tượng và chuyên ngành liên quan.',
        'Giao tiếp trôi chảy, tự nhiên với người bản xứ mà ít bị ngắt quãng.',
        'Trình bày lập luận rõ ràng, phân tích ưu/nhược điểm về nhiều chủ đề xã hội.',
      ],
    ),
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

  static CefrBenchmark? benchmarkOf(Object? value) {
    final code = parse(value);
    return code == null ? null : benchmarks[code];
  }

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
