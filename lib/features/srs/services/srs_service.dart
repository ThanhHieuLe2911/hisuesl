import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hisuesl/core/services/notification_service.dart';
import 'package:hisuesl/core/services/streak_service.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/home/services/daily_quest_service.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import '../models/srs_item.dart';

class SrsService {
  SrsService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    bool? syncBackend,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _syncBackend = syncBackend ?? (firestore == null);

  static const int maxDailyHeartRecoveries = 2;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final bool _syncBackend;
  int _localHeartRecoveriesUsed = 0;

  /// Fetches the learner's SRS queue and summary from `GET /api/srs/queue`.
  Future<SrsQueueResponse> fetchQueue({
    int limit = 10,
    bool includeUpcoming = false,
    bool excludeSpeaking = false,
  }) async {
    final query =
        'srs/queue?limit=$limit&include_upcoming=${includeUpcoming ? 1 : 0}${excludeSpeaking ? '&exclude_speaking=1' : ''}';
    final res = await ApiService.get(query, auth: true);
    if (res['success'] != true || res['data'] is! Map<String, dynamic>) {
      throw Exception(
        res['error']?.toString() ?? 'Không tải được danh sách câu cần ôn.',
      );
    }

    final data = res['data'] as Map<String, dynamic>;
    final summaryMap =
        (data['summary'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final rawItems = (data['items'] as List?) ?? const [];

    final items = rawItems
        .whereType<Map<String, dynamic>>()
        .map(SrsItem.fromJson)
        .toList();

    return SrsQueueResponse(
      summary: SrsSummary.fromJson(summaryMap),
      items: items,
    );
  }

  /// Submits one SRS review answer to `POST /api/srs/review` for authoritative
  /// grading and SM-2/Leitner interval scheduling.
  /// Pass `isRetry: true` during the in-session remediation round so server
  /// grades authoritatively without overriding the 1-day schedule set on miss.
  Future<SrsReviewResult> submitReview(
    String questionId,
    dynamic answer, {
    bool isRetry = false,
  }) async {
    final payload = <String, dynamic>{
      'question_id': questionId,
      'answer': answer,
    };
    if (isRetry) {
      payload['is_retry'] = true;
    }
    final res = await ApiService.post('srs/review', payload, auth: true);
    if (res['success'] != true || res['data'] is! Map<String, dynamic>) {
      throw Exception(
        res['error']?.toString() ?? 'Không kiểm tra được câu ôn tập.',
      );
    }
    return SrsReviewResult.fromJson(res['data'] as Map<String, dynamic>);
  }

  /// Authoritatively consumes 1 of the daily free-heart recovery slots
  /// (max 2/day) via `POST /api/srs/claim-heart`.
  Future<({bool allowed, int remaining})> _claimDailyHeartRecoverySlot() async {
    if (!_syncBackend) {
      if (_localHeartRecoveriesUsed >= maxDailyHeartRecoveries) {
        return (allowed: false, remaining: 0);
      }
      _localHeartRecoveriesUsed++;
      return (
        allowed: true,
        remaining: maxDailyHeartRecoveries - _localHeartRecoveriesUsed,
      );
    }

    try {
      final res = await ApiService.post('srs/claim-heart', const {}, auth: true);
      if (res['success'] == true && res['data'] is Map<String, dynamic>) {
        final data = res['data'] as Map<String, dynamic>;
        final allowed = data['allowed'] == true;
        final remaining = (data['remaining'] as num?)?.toInt() ?? 0;
        return (allowed: allowed, remaining: remaining);
      }
    } catch (_) {}
    // Fail-closed if server cannot validate daily quota
    return (allowed: false, remaining: 0);
  }

  /// Grants modest SRS practice points (`+5` per DUE first-attempt correct
  /// answer, max `50`; `0` in pure early practice to prevent leaderboard farming)
  /// and optionally recovers `+1 heart` (capped at max 2/day when accuracy >= 70%
  /// and current hearts < 5) inside a Firestore Transaction.
  Future<SrsSessionReward> completeSessionReward({
    required int correctCount,
    required int totalCount,
    int? dueCorrectCount,
    bool recoverHeart = false,
    bool isEarlyPractice = false,
  }) async {
    final bool passed = totalCount > 0 && (correctCount / totalCount) >= 0.7;
    final int eligiblePointCount =
        isEarlyPractice ? 0 : (dueCorrectCount ?? correctCount);
    final int pointsEarned = (eligiblePointCount * 5).clamp(0, 50);

    final user = _auth.currentUser;
    if (user == null) {
      return SrsSessionReward(
        pointsEarned: 0,
        heartRecovered: false,
        newHearts: 0,
        passed: passed,
      );
    }

    final userRef = _firestore.collection('users').doc(user.uid);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);

    bool heartCapReached = false;
    int heartRemaining = maxDailyHeartRecoveries;
    bool canGrantHeart = false;

    if (recoverHeart && passed) {
      final preSnap = await userRef.get();
      final preHearts = (preSnap.data()?['hearts'] as num?)?.toInt() ?? 5;
      if (preHearts < 5) {
        final claim = await _claimDailyHeartRecoverySlot();
        canGrantHeart = claim.allowed;
        heartCapReached = !claim.allowed;
        heartRemaining = claim.remaining;
      }
    }

    bool heartRecovered = false;
    int finalHearts = 0;
    int finalDayStreak = 0;
    bool streakIncremented = false;
    final now = DateTime.now();
    final todayKey = DailyQuestService.dateKeyFor(now);
    final dailyQuestRef = userRef.collection('dailyQuests').doc(todayKey);

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(userRef);
      final existingQuest = totalCount > 0 ? await tx.get(dailyQuestRef) : null;
      if (!snap.exists) return;
      final data = snap.data() ?? <String, dynamic>{};

      final int currentHearts = (data['hearts'] as num?)?.toInt() ?? 0;
      final int currentPoints = (data['points'] as num?)?.toInt() ?? 0;
      final int currentTotalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
      final int currentStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;
      final DateTime? lastLearnDate =
          StreakService.parseTimestamp(data['lastLearnDate']);
      final String name = (data['name'] as String?) ?? 'Người học HisuESL';

      finalHearts = currentHearts;
      finalDayStreak = currentStreak;
      final updates = <String, dynamic>{};

      if (pointsEarned > 0) {
        updates['points'] = currentPoints + pointsEarned;
        updates['totalPoints'] = currentTotalPoints + pointsEarned;
      }

      if (canGrantHeart && currentHearts < 5) {
        finalHearts = (currentHearts + 1).clamp(0, 5);
        heartRecovered = true;
        updates['hearts'] = finalHearts;
        if (finalHearts >= 5) {
          updates['lastHeartUpdate'] = null;
        }
      }

      // Any completed SRS review session with >= 1 answered item keeps/extends daily streak.
      if (totalCount > 0) {
        final nextStreakRes = StreakService.computeNextStreak(
          currentStreak: currentStreak,
          lastLearnDate: lastLearnDate,
          now: now,
        );
        finalDayStreak = nextStreakRes.nextStreak;
        streakIncremented = nextStreakRes.incremented;
        updates['dayStreak'] = finalDayStreak;
        updates['lastLearnDate'] = now;

        final prevReviews =
            (existingQuest?.data()?['srsReviewsCompleted'] as num?)?.toInt() ??
                0;
        if (existingQuest?.exists == true) {
          tx.update(dailyQuestRef, {
            'srsReviewsCompleted': prevReviews + 1,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          tx.set(dailyQuestRef, {
            'dateKey': todayKey,
            'srsReviewsCompleted': 1,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }

      if (updates.isNotEmpty) {
        tx.update(userRef, updates);
      }

      if (pointsEarned > 0 || streakIncremented) {
        tx.set(
          leaderboardRef,
          {
            'uid': user.uid,
            'name': name.isEmpty ? 'Người học HisuESL' : name,
            'totalPoints': currentTotalPoints + pointsEarned,
            'dayStreak': finalDayStreak,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
    });

    if (_syncBackend && (pointsEarned > 0 || heartRecovered || streakIncremented)) {
      unawaited(
        AuthService(auth: _auth, firestore: _firestore)
            .syncCurrentUserToBackend()
            .catchError((_) => false),
      );
    }

    return SrsSessionReward(
      pointsEarned: pointsEarned,
      heartRecovered: heartRecovered,
      newHearts: finalHearts,
      passed: passed,
      heartCapReached: heartCapReached,
      heartRecoveriesRemaining: heartRemaining,
      newDayStreak: finalDayStreak,
      streakIncremented: streakIncremented,
    );
  }

  /// Clamps scheduled SRS reminder time to sensible daytime hours (08:30–21:59)
  /// so learners are never woken up at midnight/early morning.
  static DateTime computeSafeReminderTime(DateTime target, {DateTime? now}) {
    final current = now ?? DateTime.now();
    var candidate = target.isAfter(current.add(const Duration(minutes: 5)))
        ? target
        : current.add(const Duration(hours: 2));

    if (candidate.hour >= 22) {
      final nextDay = candidate.add(const Duration(days: 1));
      candidate = DateTime(nextDay.year, nextDay.month, nextDay.day, 8, 30);
    } else if (candidate.hour < 8) {
      candidate = DateTime(candidate.year, candidate.month, candidate.day, 8, 30);
    }
    return candidate;
  }

  /// Schedules or cancels the dedicated SRS reminder notification (ID = 2)
  /// based on the latest server summary.
  Future<void> syncSrsReminderNotification(SrsSummary summary) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool('isReminderEnabled') ?? true;
      if (!enabled) {
        await NotificationService().cancelSrsNotification();
        return;
      }

      if (summary.dueCount > 0) {
        final target = computeSafeReminderTime(
          DateTime.now().add(const Duration(hours: 2)),
        );
        await NotificationService().scheduleSrsReviewNotification(
          scheduledAt: target,
          dueCount: summary.dueCount,
        );
      } else if (summary.nextDueAt != null) {
        final target = computeSafeReminderTime(summary.nextDueAt!);
        await NotificationService().scheduleSrsReviewNotification(
          scheduledAt: target,
          dueCount: 1,
        );
      } else {
        await NotificationService().cancelSrsNotification();
      }
    } catch (_) {
      // Safe no-op in headless/test environments without notification channel
    }
  }
}
