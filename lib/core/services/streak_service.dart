import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';

/// Visual state of the learner's daily streak (Duolingo 3-state model):
/// - [inactive]: streak is 0 (new user or expired >= 2 calendar days ago).
/// - [pendingToday]: learned yesterday; must finish 1 activity before 23:59 today.
/// - [activeToday]: already completed at least 1 learning activity today.
enum StreakVisualState { inactive, pendingToday, activeToday }

class StreakSnapshot {
  final int effectiveStreak;
  final int lostStreak;
  final bool isBroken;
  final bool learnedToday;
  final StreakVisualState visualState;
  final Duration remainingBeforeMidnight;

  const StreakSnapshot({
    required this.effectiveStreak,
    required this.lostStreak,
    required this.isBroken,
    required this.learnedToday,
    required this.visualState,
    required this.remainingBeforeMidnight,
  });
}

class StreakResetResult {
  final bool wasReset;
  final int previousStreak;

  const StreakResetResult({
    required this.wasReset,
    required this.previousStreak,
  });

  static const none = StreakResetResult(wasReset: false, previousStreak: 0);
}

class StreakUpdateResult {
  final int newStreak;
  final bool incrementedToday;
  final bool restartedFromZero;

  const StreakUpdateResult({
    required this.newStreak,
    required this.incrementedToday,
    required this.restartedFromZero,
  });
}

class DailyLoginStreakResult {
  final int newStreak;
  final bool wasBroken;
  final int previousBrokenStreak;
  final bool incrementedToday;

  const DailyLoginStreakResult({
    required this.newStreak,
    required this.wasBroken,
    required this.previousBrokenStreak,
    required this.incrementedToday,
  });

  static const none = DailyLoginStreakResult(
    newStreak: 0,
    wasBroken: false,
    previousBrokenStreak: 0,
    incrementedToday: false,
  );
}

/// Centralized Duolingo-style Calendar-Day Streak engine (00:00 – 23:59 local).
///
/// Rules:
/// - Calendar-day boundary at 00:00 (NOT a rigid 24h sliding window):
///   e.g. finishing at 18:00 Dec 14 and returning at 23:50 Dec 15 counts as
///   consecutive (`diff == 1`) and increments streak by +1.
/// - Missing an entire calendar day (`diff >= 2`) breaks the streak:
///   on app open [checkAndResetExpiredStreak] immediately resets `dayStreak`
///   to `0` across Firestore, Leaderboard, and MySQL Admin, and returns
///   `previousStreak` so the UI informs the learner clearly.
/// - Completing ANY genuine learning activity (Quiz, Flashcard vocabulary,
///   or SRS review session with >= 1 answered item) invokes the same
///   [computeNextStreak] progression so streaks never break unfairly.
class StreakService {
  StreakService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    bool? syncBackend,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _syncBackend = syncBackend ?? (firestore == null);

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final bool _syncBackend;

  /// Returns calendar-day difference `today - lastLearnDay` in local time.
  static int calendarDayDiff(DateTime lastLearnDate, DateTime now) {
    final localNow = now.toLocal();
    final localLast = lastLearnDate.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final lastDay = DateTime(localLast.year, localLast.month, localLast.day);
    return today.difference(lastDay).inDays;
  }

  /// Evaluates current display & expiration status from Firestore fields.
  static StreakSnapshot evaluate({
    required int rawStreak,
    required DateTime? lastLearnDate,
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now()).toLocal();
    final nextMidnight =
        DateTime(current.year, current.month, current.day + 1);
    final remaining = nextMidnight.difference(current);

    if (rawStreak <= 0 || lastLearnDate == null) {
      return StreakSnapshot(
        effectiveStreak: 0,
        lostStreak: 0,
        isBroken: false,
        learnedToday: false,
        visualState: StreakVisualState.inactive,
        remainingBeforeMidnight: remaining,
      );
    }

    final diff = calendarDayDiff(lastLearnDate, current);
    if (diff <= 0) {
      return StreakSnapshot(
        effectiveStreak: rawStreak,
        lostStreak: 0,
        isBroken: false,
        learnedToday: true,
        visualState: StreakVisualState.activeToday,
        remainingBeforeMidnight: remaining,
      );
    }
    if (diff == 1) {
      return StreakSnapshot(
        effectiveStreak: rawStreak,
        lostStreak: 0,
        isBroken: false,
        learnedToday: false,
        visualState: StreakVisualState.pendingToday,
        remainingBeforeMidnight: remaining,
      );
    }

    // Missed at least 1 full calendar day (diff >= 2): streak broken!
    return StreakSnapshot(
      effectiveStreak: 0,
      lostStreak: rawStreak,
      isBroken: true,
      learnedToday: false,
      visualState: StreakVisualState.inactive,
      remainingBeforeMidnight: remaining,
    );
  }

  /// Single source of truth for advancing `dayStreak` when a learning activity
  /// completes (Quiz, Flashcard vocabulary, or SRS review).
  static ({int nextStreak, bool incremented, bool restartedFromZero})
      computeNextStreak({
    required int currentStreak,
    required DateTime? lastLearnDate,
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now()).toLocal();
    if (lastLearnDate == null || currentStreak <= 0) {
      return (nextStreak: 1, incremented: true, restartedFromZero: true);
    }

    final diff = calendarDayDiff(lastLearnDate, current);
    if (diff <= 0) {
      // Already learned today: keep current streak without double-counting
      return (
        nextStreak: currentStreak,
        incremented: false,
        restartedFromZero: false,
      );
    }
    if (diff == 1) {
      // Learned yesterday: extend consecutive streak by +1
      return (
        nextStreak: currentStreak + 1,
        incremented: true,
        restartedFromZero: false,
      );
    }
    // Missed >= 1 full calendar day: start fresh from day 1
    return (nextStreak: 1, incremented: true, restartedFromZero: true);
  }

  /// Evaluates current display & expiration status for daily login streak
  /// (`loginStreak` + `lastLoginDate`, used for login-streak achievements).
  static StreakSnapshot evaluateLoginStreak({
    required int rawLoginStreak,
    required DateTime? lastLoginDate,
    DateTime? now,
  }) {
    return evaluate(
      rawStreak: rawLoginStreak,
      lastLearnDate: lastLoginDate,
      now: now,
    );
  }

  /// Parses Firestore `Timestamp` or `DateTime` safely to local [DateTime].
  static DateTime? parseTimestamp(dynamic raw) {
    if (raw is Timestamp) return raw.toDate().toLocal();
    if (raw is DateTime) return raw.toLocal();
    return null;
  }

  /// Called when opening HomeScreen: if the learner missed >= 1 full calendar
  /// day and still has a stale `dayStreak > 0`, atomically resets `dayStreak`
  /// to `0` on Firestore + Leaderboard (+ background MySQL sync) and reports
  /// `previousStreak` so the UI can show the streak-lost dialog immediately.
  Future<StreakResetResult> checkAndResetExpiredStreak({DateTime? now}) async {
    final user = _auth.currentUser;
    if (user == null) return StreakResetResult.none;

    final userRef = _firestore.collection('users').doc(user.uid);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);
    final current = now ?? DateTime.now();

    StreakResetResult result = StreakResetResult.none;

    try {
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(userRef);
        if (!snap.exists) return;
        final data = snap.data() ?? const <String, dynamic>{};

        final int rawStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;
        final DateTime? lastLearn = parseTimestamp(data['lastLearnDate']);
        final evaluated = evaluate(
          rawStreak: rawStreak,
          lastLearnDate: lastLearn,
          now: current,
        );

        if (!evaluated.isBroken) return;

        tx.update(userRef, {'dayStreak': 0});

        final String name = (data['name'] as String?) ?? 'Người học HisuESL';
        final int totalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
        tx.set(
          leaderboardRef,
          {
            'uid': user.uid,
            'name': name.trim().isEmpty ? 'Người học HisuESL' : name.trim(),
            'totalPoints': totalPoints < 0 ? 0 : totalPoints,
            'dayStreak': 0,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );

        result = StreakResetResult(
          wasReset: true,
          previousStreak: evaluated.lostStreak,
        );
      });
    } catch (_) {
      return StreakResetResult.none;
    }

    if (result.wasReset && _syncBackend) {
      unawaited(
        AuthService(auth: _auth, firestore: _firestore)
            .syncCurrentUserToBackend()
            .catchError((_) => false),
      );
    }

    return result;
  }

  /// Atomically records today's learning activity and advances `dayStreak`
  /// (used by Flashcard completion and any standalone learning activity).
  Future<StreakUpdateResult> recordDailyLearning({DateTime? now}) async {
    final user = _auth.currentUser;
    if (user == null) {
      return const StreakUpdateResult(
        newStreak: 0,
        incrementedToday: false,
        restartedFromZero: false,
      );
    }

    final userRef = _firestore.collection('users').doc(user.uid);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);
    final current = now ?? DateTime.now();

    StreakUpdateResult result = const StreakUpdateResult(
      newStreak: 0,
      incrementedToday: false,
      restartedFromZero: false,
    );

    await _firestore.runTransaction((tx) async {
      final snap = await tx.get(userRef);
      if (!snap.exists) return;
      final data = snap.data() ?? const <String, dynamic>{};

      final int rawStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;
      final DateTime? lastLearn = parseTimestamp(data['lastLearnDate']);
      final next = computeNextStreak(
        currentStreak: rawStreak,
        lastLearnDate: lastLearn,
        now: current,
      );

      tx.update(userRef, {
        'dayStreak': next.nextStreak,
        'lastLearnDate': current,
      });

      final String name = (data['name'] as String?) ?? 'Người học HisuESL';
      final int totalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
      tx.set(
        leaderboardRef,
        {
          'uid': user.uid,
          'name': name.trim().isEmpty ? 'Người học HisuESL' : name.trim(),
          'totalPoints': totalPoints < 0 ? 0 : totalPoints,
          'dayStreak': next.nextStreak,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      result = StreakUpdateResult(
        newStreak: next.nextStreak,
        incrementedToday: next.incremented,
        restartedFromZero: next.restartedFromZero,
      );
    });

    if (result.incrementedToday && _syncBackend) {
      unawaited(
        AuthService(auth: _auth, firestore: _firestore)
            .syncCurrentUserToBackend()
            .catchError((_) => false),
      );
    }

    return result;
  }

  /// Called on app open / login / resume to update the SEPARATE daily login
  /// streak (`loginStreak` + `lastLoginDate`) used for login-streak
  /// achievements (Khởi Động 3 ngày, Kiên Trì 7 ngày, Huyền Thoại 30 ngày).
  ///
  /// IMPORTANT: Never modifies learning `dayStreak`, `lastLearnDate`, or
  /// `leaderboard/{uid}` — learning streak requires completing an actual
  /// learning activity (Flashcard, Quiz, or SRS review).
  Future<DailyLoginStreakResult> recordDailyLogin({DateTime? now}) async {
    final user = _auth.currentUser;
    if (user == null) return DailyLoginStreakResult.none;

    final userRef = _firestore.collection('users').doc(user.uid);
    final current = now ?? DateTime.now();

    DailyLoginStreakResult result = DailyLoginStreakResult.none;

    try {
      await _firestore.runTransaction((tx) async {
        final snap = await tx.get(userRef);
        if (!snap.exists) return;
        final data = snap.data() ?? const <String, dynamic>{};

        final int rawLoginStreak = (data['loginStreak'] as num?)?.toInt() ?? 0;
        final DateTime? lastLogin = parseTimestamp(data['lastLoginDate']);
        final evaluated = evaluateLoginStreak(
          rawLoginStreak: rawLoginStreak,
          lastLoginDate: lastLogin,
          now: current,
        );

        // Already recorded login today -> keep loginStreak unchanged
        if (evaluated.learnedToday && rawLoginStreak > 0) {
          result = DailyLoginStreakResult(
            newStreak: rawLoginStreak,
            wasBroken: false,
            previousBrokenStreak: 0,
            incrementedToday: false,
          );
          return;
        }

        final next = computeNextStreak(
          currentStreak: rawLoginStreak,
          lastLearnDate: lastLogin,
          now: current,
        );

        tx.update(userRef, {
          'loginStreak': next.nextStreak,
          'lastLoginDate': current,
        });

        result = DailyLoginStreakResult(
          newStreak: next.nextStreak,
          wasBroken: evaluated.isBroken,
          previousBrokenStreak: evaluated.lostStreak,
          incrementedToday: next.incremented,
        );
      });
    } catch (_) {
      return DailyLoginStreakResult.none;
    }

    return result;
  }
}
