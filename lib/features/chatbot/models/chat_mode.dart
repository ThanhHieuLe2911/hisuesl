import 'package:flutter/material.dart';

/// 3 chế độ luyện tập của Gia sư AI Hisubot (Bước 2C).
enum HisubotMode { free, roleplay, writing }

/// 8 chủ đề Đóng vai gắn với 8 Unit chuẩn của ứng dụng HisuESL.
class RoleplayTopic {
  final int id;
  final String title;
  final String partnerRole;
  final IconData icon;

  const RoleplayTopic({
    required this.id,
    required this.title,
    required this.partnerRole,
    required this.icon,
  });

  static const List<RoleplayTopic> all = [
    RoleplayTopic(
      id: 1,
      title: 'Chào hỏi',
      partnerRole: 'Bạn mới quen',
      icon: Icons.waving_hand_rounded,
    ),
    RoleplayTopic(
      id: 2,
      title: 'Thời tiết',
      partnerRole: 'Lên kế hoạch cuối tuần',
      icon: Icons.wb_sunny_rounded,
    ),
    RoleplayTopic(
      id: 3,
      title: 'Thời gian',
      partnerRole: 'Hẹn lịch học nhóm',
      icon: Icons.schedule_rounded,
    ),
    RoleplayTopic(
      id: 4,
      title: 'Mua sắm',
      partnerRole: 'Nhân viên cửa hàng',
      icon: Icons.shopping_bag_rounded,
    ),
    RoleplayTopic(
      id: 5,
      title: 'Thể thao',
      partnerRole: 'Bạn tập thể thao',
      icon: Icons.sports_soccer_rounded,
    ),
    RoleplayTopic(
      id: 6,
      title: 'Công việc',
      partnerRole: 'Phỏng vấn / Đồng nghiệp',
      icon: Icons.work_rounded,
    ),
    RoleplayTopic(
      id: 7,
      title: 'Thường ngày',
      partnerRole: 'Chia sẻ lịch trình',
      icon: Icons.coffee_rounded,
    ),
    RoleplayTopic(
      id: 8,
      title: 'Giáo dục',
      partnerRole: 'Cố vấn học tập',
      icon: Icons.school_rounded,
    ),
  ];

  static RoleplayTopic byId(int id) {
    return all.firstWhere((t) => t.id == id, orElse: () => all.first);
  }
}

/// Cấu hình chế độ đang chọn của một cuộc trò chuyện Hisubot.
/// Lưu gọn vào trường `conversations.mode` (`free`, `roleplay:1`..`roleplay:8`, `writing`)
/// nên tương thích 100% với `firestore.rules` hiện tại (1–50 ký tự).
class ChatModeConfig {
  final HisubotMode mode;
  final int topicId;

  const ChatModeConfig({
    this.mode = HisubotMode.free,
    this.topicId = 1,
  });

  static const ChatModeConfig defaultFree = ChatModeConfig();

  factory ChatModeConfig.parse(String? raw) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value == 'writing') {
      return const ChatModeConfig(mode: HisubotMode.writing);
    }
    if (value.startsWith('roleplay')) {
      final match = RegExp(r'^roleplay:(\d+)$').firstMatch(value);
      final parsedId = match != null ? int.tryParse(match.group(1)!) ?? 1 : 1;
      final safeId = (parsedId >= 1 && parsedId <= 8) ? parsedId : 1;
      return ChatModeConfig(mode: HisubotMode.roleplay, topicId: safeId);
    }
    return defaultFree;
  }

  String get storageKey {
    switch (mode) {
      case HisubotMode.roleplay:
        return 'roleplay:$topicId';
      case HisubotMode.writing:
        return 'writing';
      case HisubotMode.free:
        return 'free';
    }
  }

  String get apiMode {
    switch (mode) {
      case HisubotMode.roleplay:
        return 'roleplay';
      case HisubotMode.writing:
        return 'writing';
      case HisubotMode.free:
        return 'free';
    }
  }

  RoleplayTopic get topic => RoleplayTopic.byId(topicId);

  int get maxChars => mode == HisubotMode.writing ? 1500 : 500;

  String get tabLabel {
    switch (mode) {
      case HisubotMode.free:
        return 'Gia sư';
      case HisubotMode.roleplay:
        return 'Đóng vai';
      case HisubotMode.writing:
        return 'Sửa bài viết';
    }
  }

  String get drawerBadge {
    switch (mode) {
      case HisubotMode.free:
        return 'Gia sư';
      case HisubotMode.roleplay:
        return 'Đóng vai • ${topic.title}';
      case HisubotMode.writing:
        return 'Sửa bài viết';
    }
  }

  Color get accentColor {
    switch (mode) {
      case HisubotMode.free:
        return Colors.blueAccent;
      case HisubotMode.roleplay:
        return Colors.teal;
      case HisubotMode.writing:
        return Colors.deepPurple;
    }
  }

  IconData get icon {
    switch (mode) {
      case HisubotMode.free:
        return Icons.auto_awesome_rounded;
      case HisubotMode.roleplay:
        return Icons.forum_rounded;
      case HisubotMode.writing:
        return Icons.edit_note_rounded;
    }
  }

  String get inputHint {
    switch (mode) {
      case HisubotMode.free:
        return 'Hỏi từ vựng, ngữ pháp...';
      case HisubotMode.roleplay:
        return 'Nhắn tiếng Anh để tiếp tục hội thoại...';
      case HisubotMode.writing:
        return 'Nhập câu hoặc đoạn tiếng Anh cần sửa...';
    }
  }

  String buildGreeting({required String userName, required String levelTag}) {
    switch (mode) {
      case HisubotMode.roleplay:
        return 'Chào $userName! Chúng ta đang ở chế độ **Đóng vai — ${topic.title}** (${topic.partnerRole}).\n\n'
            'Mình sẽ trò chuyện bằng tiếng Anh phù hợp trình độ **$levelTag** và gợi ý sửa lỗi nhẹ cuối mỗi lượt.\n'
            'Bấm gợi ý bên dưới để mình mở lời trước, hoặc gửi lời chào tiếng Anh của bạn ngay nhé!';
      case HisubotMode.writing:
        return 'Chào $userName! Đây là chế độ **Sửa bài viết tiếng Anh** cho trình độ **$levelTag**.\n\n'
            'Hãy dán một câu hoặc đoạn văn tiếng Anh (tối đa 1.500 ký tự). Mình sẽ chấm điểm, viết lại bản chuẩn, giải thích từng lỗi ngữ pháp và gợi ý cách diễn đạt tự nhiên hơn nhé!';
      case HisubotMode.free:
        return 'Xin chào $userName! Mình là **Hisubot**, gia sư tiếng Anh của bạn.\n\n'
            'Trình độ hiện tại: **$levelTag**\n'
            'Mình có thể giải thích từ vựng kèm IPA, ngữ pháp và giúp bạn ôn các câu từng làm sai. Bạn muốn bắt đầu từ đâu nào?';
    }
  }

  List<String> quickPrompts(String levelTag) {
    final safeLevel =
        ['A1', 'A2', 'B1', 'B2'].contains(levelTag) ? levelTag : 'A1';
    switch (mode) {
      case HisubotMode.roleplay:
        return [
          'Bắt đầu hội thoại chủ đề ${topic.title} nhé, hãy chào mình trước bằng tiếng Anh!',
          "Hi! Let's practice ${topic.title.toLowerCase()} together.",
          'Cho mình 3 mẫu câu mở đầu dễ dùng cho tình huống này nhé.',
        ];
      case HisubotMode.writing:
        if (safeLevel == 'B1' || safeLevel == 'B2') {
          return [
            'Gợi ý cho mình 1 đề viết đoạn văn ngắn mức $safeLevel nhé.',
            'In my opinion, technology bring many benefit for student, however it make people less communicate face to face.',
            'I am writing to apply for this job because I have many experiences in working with team.',
          ];
        }
        return [
          'Gợi ý cho mình 1 đề viết ngắn phù hợp mức $safeLevel nhé.',
          'My name is Minh. Yesterday I go to school with my friend and we plays football.',
          'I very like learn English because it help me talk with foreign friend.',
        ];
      case HisubotMode.free:
        return [
          'Ôn giúp mình các câu mình hay làm sai gần đây nhé!',
          'Giải thích 3 điểm ngữ pháp quan trọng cho trình độ $safeLevel.',
          'Cho mình 5 từ vựng hay dùng ở mức $safeLevel kèm phiên âm IPA.',
        ];
    }
  }

  /// Trích xuất phần TIẾNG ANH sạch từ phản hồi Markdown của Hisubot để TTS đọc chuẩn
  /// (không đọc nhầm phần giải thích tiếng Việt). Trả về `null` nếu không có đoạn tiếng Anh phù hợp.
  static String? extractEnglishForTts(String markdownText, HisubotMode mode) {
    final raw = markdownText.trim();
    if (raw.isEmpty) return null;

    String candidate = '';
    if (mode == HisubotMode.roleplay) {
      // Quy ước System Prompt: phần trên đường kẻ `---` là hội thoại hoàn toàn bằng tiếng Anh.
      final parts = raw.split(RegExp(r'\n\s*(?:---|\*\*\*)\s*\n'));
      candidate = parts.first.trim();
    } else if (mode == HisubotMode.writing) {
      // Quy ước System Prompt: bản viết đã sửa nằm trong trích dẫn blockquote (`> ...`).
      final quoteLines = raw
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.startsWith('>'))
          .map((l) => l.replaceFirst(RegExp(r'^>+\s*'), ''))
          .where((l) => l.isNotEmpty)
          .toList();
      if (quoteLines.isEmpty) return null;
      candidate = quoteLines.join(' ');
    } else {
      return null;
    }

    // Dọn ký tự Markdown & phiên âm IPA /.../
    candidate = candidate
        .replaceAll(RegExp(r'/[^/\n]{1,40}/'), ' ')
        .replaceAll(RegExp(r'[`*_#>]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (candidate.length < 4) return null;

    // Tránh đọc nhầm nếu đoạn trích chứa nhiều dấu tiếng Việt (vd tin nhắn chào hoặc từ chối lạc đề)
    final vietnameseChars = RegExp(
      r'[àáảãạăằắẳẵặâầấẩẫậđèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵ]',
      caseSensitive: false,
    ).allMatches(candidate).length;
    if (vietnameseChars >= 3) return null;

    return candidate;
  }

  @override
  bool operator ==(Object other) =>
      other is ChatModeConfig &&
      other.mode == mode &&
      (mode != HisubotMode.roleplay || other.topicId == topicId);

  @override
  int get hashCode =>
      Object.hash(mode, mode == HisubotMode.roleplay ? topicId : 0);
}

/// Trạng thái bảo vệ chống spam & khóa leo thang của Hisubot trả về từ máy chủ.
class ChatSpamGuardStatus {
  final bool isBanned;
  final int banStage;
  final int banMinutes;
  final int remainingSeconds;
  final bool inProbation;
  final int probationRemainingSeconds;
  final int warningCount;
  final int warningsBeforeBan;
  final String? lastSpamReason;

  const ChatSpamGuardStatus({
    required this.isBanned,
    required this.banStage,
    required this.banMinutes,
    required this.remainingSeconds,
    required this.inProbation,
    required this.probationRemainingSeconds,
    required this.warningCount,
    required this.warningsBeforeBan,
    this.lastSpamReason,
  });

  factory ChatSpamGuardStatus.fromJson(Map<String, dynamic> json) {
    return ChatSpamGuardStatus(
      isBanned: json['is_banned'] == true,
      banStage: (json['ban_stage'] as num?)?.toInt() ?? 0,
      banMinutes: (json['ban_minutes'] as num?)?.toInt() ?? 0,
      remainingSeconds: (json['remaining_seconds'] as num?)?.toInt() ?? 0,
      inProbation: json['in_probation'] == true,
      probationRemainingSeconds:
          (json['probation_remaining_seconds'] as num?)?.toInt() ?? 0,
      warningCount: (json['warning_count'] as num?)?.toInt() ?? 0,
      warningsBeforeBan: (json['warnings_before_ban'] as num?)?.toInt() ?? 2,
      lastSpamReason: json['last_spam_reason']?.toString(),
    );
  }

  static String formatCountdown(int totalSeconds) {
    final s = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = s ~/ 3600;
    final minutes = (s % 3600) ~/ 60;
    final seconds = s % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      final hh = hours.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '$mm:$ss';
  }
}

/// Thông tin hạn mức sử dụng Hisubot trả về từ máy chủ (`GET /api/chat/quota` hoặc cuối SSE).
class ChatQuotaInfo {
  final int remainingToday;
  final int dailyLimit;
  final int remainingHour;
  final int hourLimit;
  final ChatSpamGuardStatus? spamGuard;

  const ChatQuotaInfo({
    required this.remainingToday,
    required this.dailyLimit,
    required this.remainingHour,
    required this.hourLimit,
    this.spamGuard,
  });

  factory ChatQuotaInfo.fromJson(Map<String, dynamic> json) {
    final perDay = (json['per_day'] as Map<String, dynamic>?) ?? const {};
    final perHour = (json['per_hour'] as Map<String, dynamic>?) ?? const {};
    final rawSpam = json['spam_guard'];
    return ChatQuotaInfo(
      remainingToday: (json['remaining_today'] as num?)?.toInt() ??
          (perDay['remaining'] as num?)?.toInt() ??
          60,
      dailyLimit: (json['daily_limit'] as num?)?.toInt() ??
          (perDay['limit'] as num?)?.toInt() ??
          60,
      remainingHour: (perHour['remaining'] as num?)?.toInt() ?? 25,
      hourLimit: (perHour['limit'] as num?)?.toInt() ?? 25,
      spamGuard: rawSpam is Map<String, dynamic>
          ? ChatSpamGuardStatus.fromJson(rawSpam)
          : null,
    );
  }
}
