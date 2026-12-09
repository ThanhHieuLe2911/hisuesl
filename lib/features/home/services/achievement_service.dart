import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';

// Model đơn giản cho Thành tựu
class Achievement {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final int rewardPoints;

  Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    this.rewardPoints = 500,
  });
}

class AchievementService {
  AchievementService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    bool? syncBackend,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _syncBackend = syncBackend ?? (firestore == null);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final bool _syncBackend;

  // --- DANH SÁCH THÀNH TỰU (Cấu hình tại đây) ---
  final List<Achievement> allAchievements = [
    Achievement(
      id: 'streak_3',
      title: 'Khởi Động',
      description: 'Đạt chuỗi 3 ngày liên tiếp',
      icon: Icons.local_fire_department,
      color: Colors.orange,
    ),
    Achievement(
      id: 'streak_7',
      title: 'Kiên Trì',
      description: 'Đạt chuỗi 7 ngày liên tiếp',
      icon: Icons.whatshot,
      color: Colors.red,
    ),
    Achievement(
      id: 'points_1000',
      title: 'Triệu Phú',
      description: 'Tích lũy 1000 điểm',
      icon: Icons.diamond,
      color: Colors.blue,
    ),
    Achievement(
      id: 'learned_5',
      title: 'Học Giả',
      description: 'Hoàn thành 5 bài học',
      icon: Icons.school,
      color: Colors.green,
    ),
    Achievement(
      id: 'rank_pro',
      title: 'Tinh Anh',
      description: 'Đạt mốc 2000 điểm tổng',
      icon: Icons.military_tech,
      color: Colors.amber,
    ),
    Achievement(
      id: 'streak_30',
      title: 'Huyền Thoại',
      description: 'Chuỗi 30 ngày bất bại',
      icon: Icons.auto_awesome,
      color: Colors.purple,
    ),
  ];

  /// Kiểm tra nhanh phía client xem có thành tựu nào đủ điều kiện nhưng chưa nhận không.
  bool hasPendingAchievements(Map<String, dynamic> userData) {
    final claimed = ((userData['achievements'] as List?) ?? const [])
        .map((e) => e.toString())
        .toSet();
    final streak = (userData['dayStreak'] as num?)?.toInt() ?? 0;
    final totalPoints = (userData['totalPoints'] as num?)?.toInt() ?? 0;
    final learnedCount = ((userData['learnedUnits'] as List?) ?? const []).length;

    for (final ach in allAchievements) {
      if (!claimed.contains(ach.id) &&
          _isMet(ach.id, streak, totalPoints, learnedCount)) {
        return true;
      }
    }
    return false;
  }

  bool _isMet(String id, int streak, int totalPoints, int learnedCount) {
    switch (id) {
      case 'streak_3':
        return streak >= 3;
      case 'streak_7':
        return streak >= 7;
      case 'streak_30':
        return streak >= 30;
      case 'points_1000':
        return totalPoints >= 1000;
      case 'rank_pro':
        return totalPoints >= 2000;
      case 'learned_5':
        return learnedCount >= 5;
      default:
        return false;
    }
  }

  /// Kiểm tra & cộng thưởng thành tựu bằng Firestore Transaction để chống cộng trùng
  /// kể cả khi nhiều luồng/màn hình gọi đồng thời.
  Future<List<String>> checkAndClaimAchievements(
      Map<String, dynamic> userData) async {
    final user = _auth.currentUser;
    if (user == null) return [];
    if (!hasPendingAchievements(userData)) return [];

    final userRef = _firestore.collection('users').doc(user.uid);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);

    final unlockedNames = <String>[];

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(userRef);
      if (!snap.exists) return;
      final fresh = snap.data() ?? <String, dynamic>{};

      final claimed = ((fresh['achievements'] as List?) ?? const [])
          .map((e) => e.toString())
          .toSet();
      final streak = (fresh['dayStreak'] as num?)?.toInt() ?? 0;
      final totalPoints = (fresh['totalPoints'] as num?)?.toInt() ?? 0;
      final learnedCount =
          ((fresh['learnedUnits'] as List?) ?? const []).length;

      final newClaimedIds = <String>[];
      int totalReward = 0;

      for (final ach in allAchievements) {
        if (!claimed.contains(ach.id) &&
            _isMet(ach.id, streak, totalPoints, learnedCount)) {
          newClaimedIds.add(ach.id);
          unlockedNames.add(ach.title);
          totalReward += ach.rewardPoints;
        }
      }

      if (newClaimedIds.isEmpty) return;

      tx.update(userRef, {
        'achievements': FieldValue.arrayUnion(newClaimedIds),
        'points': FieldValue.increment(totalReward),
        'totalPoints': FieldValue.increment(totalReward),
      });

      final name = (fresh['name'] as String?) ?? 'Người học HisuESL';
      tx.set(
        leaderboardRef,
        {
          'uid': user.uid,
          'name': name.isEmpty ? 'Người học HisuESL' : name,
          'totalPoints': totalPoints + totalReward,
          'dayStreak': streak,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    });

    if (unlockedNames.isNotEmpty && _syncBackend) {
      try {
        await AuthService(auth: _auth, firestore: _firestore)
            .syncCurrentUserToBackend();
      } catch (_) {}
    }

    return unlockedNames;
  }
}