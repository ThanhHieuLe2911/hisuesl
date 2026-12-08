import 'package:cloud_firestore/cloud_firestore.dart';

class LeaderboardService {
  LeaderboardService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// Reads Top 20 learners from the dedicated public `leaderboard` collection
  /// (never reads other users' private `users/{uid}` documents containing emails).
  Stream<QuerySnapshot<Map<String, dynamic>>> getLeaderboard() {
    return _firestore
        .collection('leaderboard')
        .orderBy('totalPoints', descending: true)
        .limit(20)
        .snapshots();
  }

  String getRankTitle(int totalPoints) {
    if (totalPoints <= 500) return "Tân Binh Khởi Nguyên";
    if (totalPoints <= 2000) return "Dũng Sĩ Tinh Anh";
    if (totalPoints <= 5000) return "Bậc Thầy Thông Thái";
    if (totalPoints <= 10000) return "Đại Tướng Chinh Phạt";
    if (totalPoints <= 20000) return "Chiến Thần Bất Bại";
    return "👑 Tượng Đài Bất Diệt";
  }
}
