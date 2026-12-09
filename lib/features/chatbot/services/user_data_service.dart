import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../../../core/models/cefr_level.dart';

class UserDataService {
  UserDataService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get _uid {
    if (_auth.currentUser == null) {
      throw Exception('User chưa đăng nhập');
    }
    return _auth.currentUser!.uid;
  }

  DocumentReference get _userDoc => _db.collection('users').doc(_uid);

  Future<UserData?> getUserData() async {
    try {
      final doc = await _userDoc.get();
      if (!doc.exists) return null;
      final data = doc.data() as Map<String, dynamic>;
      return UserData.fromMap(data);
    } catch (e) {
      if (kDebugMode) debugPrint('Lỗi lấy user data: $e');
      return null;
    }
  }

  Stream<UserData?> streamUserData() {
    return _userDoc.snapshots().map((doc) {
      if (!doc.exists) return null;
      return UserData.fromMap(doc.data() as Map<String, dynamic>);
    });
  }
}

class UserData {
  final String name;
  final String level;
  final List<dynamic> learnedUnits;

  static const Map<int, String> _unitTitles = {
    1: 'Chào hỏi',
    2: 'Thời tiết',
    3: 'Thời gian',
    4: 'Mua sắm',
    5: 'Thể thao',
    6: 'Công việc',
    7: 'Hoạt động thường ngày',
    8: 'Giáo dục',
  };

  UserData({
    required this.name,
    required this.level,
    required this.learnedUnits,
  });

  factory UserData.fromMap(Map<String, dynamic> map) {
    return UserData(
      name: map['name'] as String? ?? 'Bạn',
      level: map['level'] as String? ?? 'Chưa chọn',
      learnedUnits: map['learnedUnits'] as List<dynamic>? ?? [],
    );
  }

  String get levelTag => CefrLevel.parse(level) ?? 'Chưa chọn';

  String get learnedUnitsSummary {
    if (learnedUnits.isEmpty) return 'Chưa hoàn thành chủ đề nào';
    final names = learnedUnits
        .map((id) => _unitTitles[int.tryParse(id.toString())] ?? 'Unit $id')
        .toSet()
        .toList();
    return '${names.length} chủ đề (${names.join(', ')})';
  }

  String buildSystemPrompt() {
    return '''Bạn là Hisubot, gia sư tiếng Anh thân thiện cho ứng dụng HisuESL.
Thông tin học viên:
- Tên: $name
- Trình độ CEFR hiện tại: $levelTag ($level)
- Các chủ đề đã học: $learnedUnitsSummary

QUAN TRỌNG: Không lặp lại nguyên văn câu hỏi của người dùng; hãy trả lời trực tiếp, súc tích và hữu ích.

Hướng dẫn sư phạm:
1. Điều chỉnh từ vựng và ví dụ tiếng Anh phù hợp trình độ $levelTag của học viên.
2. Khi phù hợp, liên hệ với các chủ đề học viên đã học ($learnedUnitsSummary).
3. Giải thích rõ ràng bằng tiếng Việt, kèm ví dụ tiếng Anh (và phiên âm IPA nếu giải thích từ vựng).
4. Sử dụng Markdown gọn gàng (in đậm từ khóa, danh sách gạch đầu dòng).
5. Khích lệ học viên luyện tập tích cực và đặt câu hỏi gợi mở ngắn ở cuối khi phù hợp.''';
  }
}
