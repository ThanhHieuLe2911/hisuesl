import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hisuesl/core/services/streak_service.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/home/services/daily_quest_service.dart';

class Achievement {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final int targetValue;
  final int rewardPoints;

  const Achievement({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.targetValue,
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

  final List<Achievement> allAchievements = const [
    Achievement(
      id: 'streak_3',
      title: 'Khởi Động',
      description: 'Đăng nhập 3 ngày liên tiếp',
      icon: Icons.local_fire_department,
      color: Colors.orange,
      targetValue: 3,
      rewardPoints: 300,
    ),
    Achievement(
      id: 'streak_7',
      title: 'Kiên Trì',
      description: 'Đăng nhập 7 ngày liên tiếp',
      icon: Icons.whatshot,
      color: Colors.red,
      targetValue: 7,
      rewardPoints: 500,
    ),
    Achievement(
      id: 'points_1000',
      title: 'Triệu Phú',
      description: 'Tích lũy 1000 điểm',
      icon: Icons.diamond,
      color: Colors.blue,
      targetValue: 1000,
      rewardPoints: 300,
    ),
    Achievement(
      id: 'learned_5',
      title: 'Học Giả',
      description: 'Hoàn thành 5 bài học',
      icon: Icons.school,
      color: Colors.green,
      targetValue: 5,
      rewardPoints: 400,
    ),
    Achievement(
      id: 'rank_pro',
      title: 'Tinh Anh',
      description: 'Đạt mốc 2000 điểm tổng',
      icon: Icons.military_tech,
      color: Colors.amber,
      targetValue: 2000,
      rewardPoints: 500,
    ),
    Achievement(
      id: 'streak_30',
      title: 'Huyền Thoại',
      description: 'Đăng nhập 30 ngày liên tiếp',
      icon: Icons.auto_awesome,
      color: Colors.purple,
      targetValue: 30,
      rewardPoints: 1000,
    ),
  ];

  Achievement? findById(String id) {
    for (final a in allAchievements) {
      if (a.id == id) return a;
    }
    return null;
  }

  int currentValueFor(
    String id, {
    required int loginStreak,
    required int totalPoints,
    required int learnedCount,
  }) {
    switch (id) {
      case 'streak_3':
      case 'streak_7':
      case 'streak_30':
        return loginStreak;
      case 'points_1000':
      case 'rank_pro':
        return totalPoints;
      case 'learned_5':
        return learnedCount;
      default:
        return 0;
    }
  }

  bool isMet(
    Achievement ach, {
    required int loginStreak,
    required int totalPoints,
    required int learnedCount,
  }) {
    return currentValueFor(
          ach.id,
          loginStreak: loginStreak,
          totalPoints: totalPoints,
          learnedCount: learnedCount,
        ) >=
        ach.targetValue;
  }

  int _effectiveLoginStreakOf(Map<String, dynamic> userData, {DateTime? now}) {
    final rawLoginStreak = (userData['loginStreak'] as num?)?.toInt() ?? 0;
    return StreakService.evaluateLoginStreak(
      rawLoginStreak: rawLoginStreak,
      lastLoginDate: StreakService.parseTimestamp(userData['lastLoginDate']),
      now: now,
    ).effectiveStreak;
  }

  int _effectiveLearningStreakOf(Map<String, dynamic> userData, {DateTime? now}) {
    final rawStreak = (userData['dayStreak'] as num?)?.toInt() ?? 0;
    return StreakService.evaluate(
      rawStreak: rawStreak,
      lastLearnDate: StreakService.parseTimestamp(userData['lastLearnDate']),
      now: now,
    ).effectiveStreak;
  }

  /// Counts achievements that are completed and ready for the user to tap and claim.
  int countClaimable(Map<String, dynamic> userData, {DateTime? now}) {
    final claimed = ((userData['achievements'] as List?) ?? const [])
        .map((e) => e.toString())
        .toSet();
    final loginStreak = _effectiveLoginStreakOf(userData, now: now);
    final totalPoints = (userData['totalPoints'] as num?)?.toInt() ?? 0;
    final learnedCount = ((userData['learnedUnits'] as List?) ?? const []).length;

    int count = 0;
    for (final ach in allAchievements) {
      if (!claimed.contains(ach.id) &&
          isMet(
            ach,
            loginStreak: loginStreak,
            totalPoints: totalPoints,
            learnedCount: learnedCount,
          )) {
        count++;
      }
    }
    return count;
  }

  bool hasPendingAchievements(Map<String, dynamic> userData, {DateTime? now}) {
    return countClaimable(userData, now: now) > 0;
  }

  /// Tap-to-claim a single completed achievement using a Firestore Transaction.
  Future<RewardClaimResult> claimAchievement(
    String achievementId, {
    DateTime? now,
  }) async {
    final ach = findById(achievementId);
    if (ach == null) {
      return const RewardClaimResult(
        claimed: false,
        alreadyClaimed: false,
        rewardPoints: 0,
        title: '',
      );
    }

    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Vui lòng đăng nhập để nhận thưởng.');
    }

    final userRef = _firestore.collection('users').doc(user.uid);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);

    bool claimed = false;
    bool alreadyClaimed = false;

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(userRef);
      if (!snap.exists) return;
      final fresh = snap.data() ?? <String, dynamic>{};

      final claimedSet = ((fresh['achievements'] as List?) ?? const [])
          .map((e) => e.toString())
          .toSet();
      if (claimedSet.contains(ach.id)) {
        alreadyClaimed = true;
        return;
      }

      final loginStreak = _effectiveLoginStreakOf(fresh, now: now);
      final learningStreak = _effectiveLearningStreakOf(fresh, now: now);
      final totalPoints = (fresh['totalPoints'] as num?)?.toInt() ?? 0;
      final learnedCount =
          ((fresh['learnedUnits'] as List?) ?? const []).length;

      if (!isMet(
        ach,
        loginStreak: loginStreak,
        totalPoints: totalPoints,
        learnedCount: learnedCount,
      )) {
        return;
      }

      tx.update(userRef, {
        'achievements': FieldValue.arrayUnion([ach.id]),
        'points': FieldValue.increment(ach.rewardPoints),
        'totalPoints': FieldValue.increment(ach.rewardPoints),
      });

      final name = (fresh['name'] as String?) ?? 'Người học HisuESL';
      tx.set(
        leaderboardRef,
        {
          'uid': user.uid,
          'name': name.trim().isEmpty ? 'Người học HisuESL' : name.trim(),
          'totalPoints': totalPoints + ach.rewardPoints,
          'dayStreak': learningStreak,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      claimed = true;
    });

    if (claimed && _syncBackend) {
      try {
        await AuthService(auth: _auth, firestore: _firestore)
            .syncCurrentUserToBackend();
      } catch (_) {}
    }

    return RewardClaimResult(
      claimed: claimed,
      alreadyClaimed: alreadyClaimed,
      rewardPoints: claimed ? ach.rewardPoints : 0,
      title: ach.title,
    );
  }
}
