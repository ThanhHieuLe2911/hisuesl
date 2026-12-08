import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';

class ChestClaimResult {
  final bool unlocked;
  final bool alreadyClaimed;
  final int bonusAwarded;
  final String currentLevel;
  final String? nextLevel;
  final int completedCount;
  final int totalCount;

  const ChestClaimResult({
    required this.unlocked,
    required this.alreadyClaimed,
    required this.bonusAwarded,
    required this.currentLevel,
    required this.nextLevel,
    required this.completedCount,
    required this.totalCount,
  });
}

/// Manages CEFR level progression: claiming end-of-path level chests and
/// switching active CEFR level while preserving all per-level `unitProgress`.
class LevelProgressionService {
  LevelProgressionService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    AuthService? authService,
    bool syncBackend = true,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _authService = authService,
        _syncBackend = syncBackend;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final AuthService? _authService;
  final bool _syncBackend;

  AuthService get _resolvedAuthService =>
      _authService ?? AuthService(auth: _auth, firestore: _firestore);

  /// Verifies that 100% of [requiredTopicIds] in [currentLevel] have
  /// `quizPassed == true`, awards the one-time chest bonus via a Firestore
  /// transaction (`claimedLevelChests`), and advances `users/{uid}.level` to
  /// the next CEFR band (`A1 -> A2 -> B1 -> B2`).
  Future<ChestClaimResult> claimChestAndLevelUp({
    required String currentLevel,
    required List<int> requiredTopicIds,
  }) async {
    final code = CefrLevel.require(currentLevel);
    final nextLevel = CefrLevel.nextLevel(code);
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Vui lòng đăng nhập để mở rương thưởng.');
    }

    final uniqueTopics = requiredTopicIds.toSet();
    final progressSnap = await _firestore
        .collection('users')
        .doc(user.uid)
        .collection('unitProgress')
        .where('cefrLevel', isEqualTo: code)
        .get();

    final passedTopicIds = <int>{};
    for (final doc in progressSnap.docs) {
      final data = doc.data();
      if (data['quizPassed'] == true) {
        final topicId = (data['topicId'] as num?)?.toInt();
        if (topicId != null && uniqueTopics.contains(topicId)) {
          passedTopicIds.add(topicId);
        }
      }
    }

    final completedCount = passedTopicIds.length;
    final totalCount = uniqueTopics.length;
    if (totalCount == 0 || completedCount < totalCount) {
      return ChestClaimResult(
        unlocked: false,
        alreadyClaimed: false,
        bonusAwarded: 0,
        currentLevel: code,
        nextLevel: nextLevel,
        completedCount: completedCount,
        totalCount: totalCount,
      );
    }

    final userRef = _firestore.collection('users').doc(user.uid);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);

    late bool alreadyClaimed;
    late int bonusAwarded;

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(userRef);
      final data = snap.data() ?? <String, dynamic>{};

      final claimedRaw = (data['claimedLevelChests'] as List?) ?? const [];
      final claimed = claimedRaw.map((e) => e.toString()).toSet();
      alreadyClaimed = claimed.contains(code);
      bonusAwarded = alreadyClaimed ? 0 : CefrLevel.bonusForChest(code);

      final currentTotalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
      final currentStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;
      final name = (data['name'] as String?) ?? user.displayName ?? 'Người học HisuESL';

      final updates = <String, dynamic>{};
      if (!alreadyClaimed) {
        updates['claimedLevelChests'] = FieldValue.arrayUnion([code]);
        updates['points'] = FieldValue.increment(bonusAwarded);
        updates['totalPoints'] = FieldValue.increment(bonusAwarded);
      }
      if (nextLevel != null) {
        updates['level'] = nextLevel;
      }

      if (updates.isNotEmpty) {
        if (snap.exists) {
          tx.update(userRef, updates);
        } else {
          tx.set(userRef, updates, SetOptions(merge: true));
        }
      }

      tx.set(
        leaderboardRef,
        {
          'uid': user.uid,
          'name': name.isEmpty ? 'Người học HisuESL' : name,
          'totalPoints': currentTotalPoints + bonusAwarded,
          'dayStreak': currentStreak,
          'level': nextLevel ?? code,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    });

    if (_syncBackend) {
      await _resolvedAuthService.syncCurrentUserToBackend();
    }

    return ChestClaimResult(
      unlocked: true,
      alreadyClaimed: alreadyClaimed,
      bonusAwarded: bonusAwarded,
      currentLevel: code,
      nextLevel: nextLevel,
      completedCount: completedCount,
      totalCount: totalCount,
    );
  }

  /// Switches the active CEFR level without resetting or erasing any existing
  /// `unitProgress` documents from other CEFR levels.
  Future<String> switchLevel(String targetLevel) async {
    final code = CefrLevel.require(targetLevel);
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Vui lòng đăng nhập để đổi trình độ.');
    }

    final userRef = _firestore.collection('users').doc(user.uid);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(userRef);
      final data = snap.data() ?? <String, dynamic>{};
      final name = (data['name'] as String?) ?? user.displayName ?? 'Người học HisuESL';
      final totalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
      final dayStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;

      if (snap.exists) {
        tx.update(userRef, {'level': code});
      } else {
        tx.set(userRef, {'level': code}, SetOptions(merge: true));
      }
      tx.set(
        leaderboardRef,
        {
          'uid': user.uid,
          'name': name.isEmpty ? 'Người học HisuESL' : name,
          'totalPoints': totalPoints,
          'dayStreak': dayStreak,
          'level': code,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    });

    if (_syncBackend) {
      await _resolvedAuthService.syncCurrentUserToBackend();
    }
    return code;
  }
}
