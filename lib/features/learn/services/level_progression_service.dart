import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/learn/models/topic_model.dart';
import 'package:hisuesl/features/learn/models/unit_progress.dart';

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

  /// Strict sequential progression (1B):
  /// - Unit 1 (index 0) is always unlocked for vocabulary learning.
  /// - Unit k (index > 0) unlocks vocabulary ONLY after ALL preceding units
  ///   (0..index-1) have passed their quizzes (prevents legacy skipped gaps).
  static bool isVocabularyUnlocked(
    List<TopicModel> topics,
    int index,
    Map<int, UnitProgress> progress,
  ) {
    if (index < 0 || index >= topics.length) return false;
    for (int i = 0; i < index; i++) {
      if (progress[topics[i].id]?.quizPassed != true) {
        return false;
      }
    }
    return true;
  }

  /// Strict sequential progression (1B):
  /// - Unit k unlocks its Quiz ONLY when Unit k's vocabulary is sequentially
  ///   unlocked AND the learner has finished Unit k's vocabulary deck.
  static bool isQuizUnlocked(
    List<TopicModel> topics,
    int index,
    Map<int, UnitProgress> progress,
  ) {
    if (!isVocabularyUnlocked(topics, index, progress)) return false;
    final topic = topics[index];
    return progress[topic.id]?.vocabularyCompleted == true;
  }

  /// A unit counts as completed along the sequential path only if its
  /// prerequisites are satisfied and its own quiz has been passed.
  static bool isUnitCompleted(
    List<TopicModel> topics,
    int index,
    Map<int, UnitProgress> progress,
  ) {
    if (!isVocabularyUnlocked(topics, index, progress)) return false;
    final topic = topics[index];
    return progress[topic.id]?.quizPassed == true;
  }

  /// Returns the immediate preceding topic in the ordered path, or null for Unit 1.
  static TopicModel? previousTopicOf(List<TopicModel> topics, int index) {
    if (index <= 0 || index >= topics.length) return null;
    return topics[index - 1];
  }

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
}
