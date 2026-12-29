import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/models/cefr_level.dart';
import '../../../core/services/streak_service.dart';
import '../../auth/services/auth_service.dart';
import '../../home/services/daily_quest_service.dart';
import '../models/unit_progress.dart';

class ProgressService {
  ProgressService({
    FirebaseFirestore? firestore,
    String Function()? userId,
    bool? syncBackend,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _userId =
            userId ?? (() => FirebaseAuth.instance.currentUser?.uid ?? ''),
        _syncBackend = syncBackend ?? (firestore == null);
  final FirebaseFirestore _db;
  final String Function() _userId;
  final bool _syncBackend;
  DocumentReference<Map<String, dynamic>> get user {
    final uid = _userId();
    if (uid.isEmpty) throw StateError('Vui lòng đăng nhập.');
    return _db.collection('users').doc(uid);
  }

  Stream<Map<int, UnitProgress>> watch(String level) {
    final code = CefrLevel.require(level);
    // Only a small collection (topic x level); no composite index needed.
    return user.collection('unitProgress').snapshots().map((snapshot) => {
          for (final doc in snapshot.docs)
            if (doc.data()['cefrLevel'] == code && doc.data()['topicId'] is int)
              doc.data()['topicId'] as int: UnitProgress.fromJson(doc.data()),
        });
  }

  Future<void> completeVocabulary(int topicId, String level,
      {DateTime? now}) async {
    final code = CefrLevel.require(level);
    final ref = user;
    final uid = ref.id;
    final progressRef =
        ref.collection('unitProgress').doc(UnitProgress.documentId(topicId, code));
    final leaderboardRef = _db.collection('leaderboard').doc(uid);
    final current = now ?? DateTime.now();
    final todayKey = DailyQuestService.dateKeyFor(current);
    final dailyQuestRef = ref.collection('dailyQuests').doc(todayKey);
    bool streakIncremented = false;

    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final existingProgress = await tx.get(progressRef);
      final existingQuest = await tx.get(dailyQuestRef);
      final data = snap.data() ?? const <String, dynamic>{};

      final bool isFirstTimeVocab =
          existingProgress.data()?['vocabularyCompleted'] != true;

      final int currentStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;
      final DateTime? lastLearn =
          StreakService.parseTimestamp(data['lastLearnDate']);
      final next = StreakService.computeNextStreak(
        currentStreak: currentStreak,
        lastLearnDate: lastLearn,
        now: current,
      );
      streakIncremented = next.incremented;

      tx.set(
        progressRef,
        {
          'topicId': topicId,
          'cefrLevel': code,
          'vocabularyCompleted': true,
          'vocabularyCompletedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      if (isFirstTimeVocab) {
        final prevNewVocab =
            (existingQuest.data()?['newVocabCompleted'] as num?)?.toInt() ?? 0;
        if (existingQuest.exists) {
          tx.update(dailyQuestRef, {
            'newVocabCompleted': prevNewVocab + 1,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          tx.set(dailyQuestRef, {
            'dateKey': todayKey,
            'newVocabCompleted': 1,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }

      // Completing a vocabulary deck also counts toward today's Duolingo-style streak.
      tx.update(ref, {
        'learnedUnits': FieldValue.arrayUnion([topicId]),
        'dayStreak': next.nextStreak,
        'lastLearnDate': current,
      });

      final String name = (data['name'] as String?) ?? 'Người học HisuESL';
      final int totalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
      tx.set(
        leaderboardRef,
        {
          'uid': uid,
          'name': name.trim().isEmpty ? 'Người học HisuESL' : name.trim(),
          'totalPoints': totalPoints < 0 ? 0 : totalPoints,
          'dayStreak': next.nextStreak,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    });

    if (streakIncremented && _syncBackend) {
      unawaited(
        AuthService(firestore: _db)
            .syncCurrentUserToBackend()
            .catchError((_) => false),
      );
    }
  }
}
