import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:hisuesl/core/services/streak_service.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';

class DailyQuest {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final int targetCount;
  final int rewardPoints;

  const DailyQuest({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    this.targetCount = 1,
    required this.rewardPoints,
  });
}

class DailyQuestProgressSnapshot {
  final String dateKey;
  final int newVocabCompleted;
  final int newQuizPassed;
  final int srsReviewsCompleted;
  final Set<String> claimedQuests;

  const DailyQuestProgressSnapshot({
    required this.dateKey,
    this.newVocabCompleted = 0,
    this.newQuizPassed = 0,
    this.srsReviewsCompleted = 0,
    this.claimedQuests = const {},
  });

  factory DailyQuestProgressSnapshot.fromJson(
    String dateKey,
    Map<String, dynamic>? data,
  ) {
    if (data == null) {
      return DailyQuestProgressSnapshot(dateKey: dateKey);
    }
    return DailyQuestProgressSnapshot(
      dateKey: dateKey,
      newVocabCompleted: (data['newVocabCompleted'] as num?)?.toInt() ?? 0,
      newQuizPassed: (data['newQuizPassed'] as num?)?.toInt() ?? 0,
      srsReviewsCompleted: (data['srsReviewsCompleted'] as num?)?.toInt() ?? 0,
      claimedQuests: ((data['claimedQuests'] as List?) ?? const [])
          .map((e) => e.toString())
          .toSet(),
    );
  }
}

class RewardClaimResult {
  final bool claimed;
  final bool alreadyClaimed;
  final int rewardPoints;
  final String title;

  const RewardClaimResult({
    required this.claimed,
    required this.alreadyClaimed,
    required this.rewardPoints,
    required this.title,
  });
}

/// Manages daily quests stored at `users/{uid}/dailyQuests/{YYYY-MM-DD}`.
/// Resets automatically every calendar day at 00:00 local time.
class DailyQuestService {
  DailyQuestService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    bool? syncBackend,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _syncBackend = syncBackend ?? (firestore == null);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final bool _syncBackend;

  static const String checkinId = 'daily_checkin';
  static const String newVocabId = 'daily_new_vocab';
  static const String newQuizId = 'daily_new_quiz';
  static const String srsReviewId = 'daily_srs_review';

  static const List<DailyQuest> allDailyQuests = [
    DailyQuest(
      id: checkinId,
      title: 'Điểm danh hằng ngày',
      description: 'Mở ứng dụng học tập hôm nay',
      icon: Icons.event_available_rounded,
      color: Colors.blue,
      targetCount: 1,
      rewardPoints: 100,
    ),
    DailyQuest(
      id: newVocabId,
      title: 'Học từ vựng mới',
      description: 'Hoàn thành từ vựng 1 chủ đề mới',
      icon: Icons.menu_book_rounded,
      color: Colors.teal,
      targetCount: 1,
      rewardPoints: 300,
    ),
    DailyQuest(
      id: newQuizId,
      title: 'Hoàn thành bài kiểm tra mới',
      description: 'Vượt qua bài kiểm tra 1 chủ đề mới',
      icon: Icons.quiz_rounded,
      color: Colors.deepPurple,
      targetCount: 1,
      rewardPoints: 500,
    ),
    DailyQuest(
      id: srsReviewId,
      title: 'Ôn lại câu sai',
      description: 'Hoàn thành 1 lượt ôn câu sai',
      icon: Icons.replay_rounded,
      color: Colors.orange,
      targetCount: 1,
      rewardPoints: 150,
    ),
  ];

  static String dateKeyFor([DateTime? now]) {
    final d = now ?? DateTime.now();
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  static DailyQuest? findQuest(String id) {
    for (final q in allDailyQuests) {
      if (q.id == id) return q;
    }
    return null;
  }

  static int progressOf(String questId, DailyQuestProgressSnapshot snap) {
    switch (questId) {
      case checkinId:
        return 1; // Always ready when learner opens the app today
      case newVocabId:
        return snap.newVocabCompleted;
      case newQuizId:
        return snap.newQuizPassed;
      case srsReviewId:
        return snap.srsReviewsCompleted;
      default:
        return 0;
    }
  }

  static bool isCompleted(DailyQuest quest, DailyQuestProgressSnapshot snap) {
    return progressOf(quest.id, snap) >= quest.targetCount;
  }

  static bool isClaimed(DailyQuest quest, DailyQuestProgressSnapshot snap) {
    return snap.claimedQuests.contains(quest.id);
  }

  static bool isClaimable(DailyQuest quest, DailyQuestProgressSnapshot snap) {
    return isCompleted(quest, snap) && !isClaimed(quest, snap);
  }

  static int countClaimable(DailyQuestProgressSnapshot snap) {
    int count = 0;
    for (final q in allDailyQuests) {
      if (isClaimable(q, snap)) count++;
    }
    return count;
  }

  DocumentReference<Map<String, dynamic>>? todayDocRef(
      {String? uid, DateTime? now}) {
    final resolvedUid = uid ?? _auth.currentUser?.uid ?? '';
    if (resolvedUid.isEmpty) return null;
    final key = dateKeyFor(now);
    return _firestore
        .collection('users')
        .doc(resolvedUid)
        .collection('dailyQuests')
        .doc(key);
  }

  Stream<DailyQuestProgressSnapshot> watchToday({String? uid, DateTime? now}) {
    final key = dateKeyFor(now);
    final ref = todayDocRef(uid: uid, now: now);
    if (ref == null) {
      return Stream.value(DailyQuestProgressSnapshot(dateKey: key));
    }
    return ref.snapshots().map(
          (doc) => DailyQuestProgressSnapshot.fromJson(key, doc.data()),
        );
  }

  /// Records completion of a brand-new vocabulary deck (`vocabularyCompleted: false -> true`),
  /// a brand-new passed quiz (`quizPassed: false -> true`), or an SRS review session today.
  Future<void> recordProgress({
    required String field,
    String? uid,
    DateTime? now,
  }) async {
    const allowedFields = {
      'newVocabCompleted',
      'newQuizPassed',
      'srsReviewsCompleted',
    };
    if (!allowedFields.contains(field)) return;

    final resolvedUid = uid ?? _auth.currentUser?.uid ?? '';
    if (resolvedUid.isEmpty) return;

    final key = dateKeyFor(now);
    final ref = _firestore
        .collection('users')
        .doc(resolvedUid)
        .collection('dailyQuests')
        .doc(key);

    await ref.set(
      {
        'dateKey': key,
        field: FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  /// Claims a single completed daily quest via Firestore Transaction (tap-to-claim).
  Future<RewardClaimResult> claimDailyQuest(
    String questId, {
    DateTime? now,
  }) async {
    final quest = findQuest(questId);
    if (quest == null) {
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

    final key = dateKeyFor(now);
    final userRef = _firestore.collection('users').doc(user.uid);
    final questRef = userRef.collection('dailyQuests').doc(key);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);

    bool claimed = false;
    bool alreadyClaimed = false;

    await _firestore.runTransaction((tx) async {
      final userSnap = await tx.get(userRef);
      if (!userSnap.exists) return;
      final questSnap = await tx.get(questRef);

      final progress =
          DailyQuestProgressSnapshot.fromJson(key, questSnap.data());
      if (progress.claimedQuests.contains(quest.id)) {
        alreadyClaimed = true;
        return;
      }
      if (!isCompleted(quest, progress)) {
        return;
      }

      final freshUser = userSnap.data() ?? const <String, dynamic>{};
      final currentTotalPoints =
          (freshUser['totalPoints'] as num?)?.toInt() ?? 0;
      final rawStreak = (freshUser['dayStreak'] as num?)?.toInt() ?? 0;
      final effectiveStreak = StreakService.evaluate(
        rawStreak: rawStreak,
        lastLearnDate: StreakService.parseTimestamp(freshUser['lastLearnDate']),
        now: now,
      ).effectiveStreak;
      final name = (freshUser['name'] as String?) ?? 'Người học HisuESL';

      if (questSnap.exists) {
        tx.update(questRef, {
          'claimedQuests': FieldValue.arrayUnion([quest.id]),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        tx.set(questRef, {
          'dateKey': key,
          'claimedQuests': [quest.id],
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      tx.update(userRef, {
        'points': FieldValue.increment(quest.rewardPoints),
        'totalPoints': FieldValue.increment(quest.rewardPoints),
      });

      tx.set(
        leaderboardRef,
        {
          'uid': user.uid,
          'name': name.trim().isEmpty ? 'Người học HisuESL' : name.trim(),
          'totalPoints': currentTotalPoints + quest.rewardPoints,
          'dayStreak': effectiveStreak,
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
      rewardPoints: claimed ? quest.rewardPoints : 0,
      title: quest.title,
    );
  }
}
