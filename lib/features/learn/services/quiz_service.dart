import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/models/cefr_level.dart';
import '../../../core/services/streak_service.dart';
import '../../auth/services/auth_service.dart';
import '../../home/services/daily_quest_service.dart';
import '../models/unit_progress.dart';
import 'api_service.dart';

class QuizCheckResult {
  final String questionId;
  final bool isCorrect;
  final dynamic correctAnswer;
  final String displayAnswer;
  final String explanation;

  const QuizCheckResult({
    required this.questionId,
    required this.isCorrect,
    required this.correctAnswer,
    required this.displayAnswer,
    required this.explanation,
  });
}

class QuizSubmitResult {
  final int correctCount;
  final int totalQuestions;
  final double accuracy;
  final bool passed;
  final int pointsEarned;
  final int maxStreak;
  final bool alreadySubmitted;

  const QuizSubmitResult({
    required this.correctCount,
    required this.totalQuestions,
    required this.accuracy,
    required this.passed,
    required this.pointsEarned,
    required this.maxStreak,
    this.alreadySubmitted = false,
  });
}

class QuizService {
  QuizService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    bool? syncBackend,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _syncBackend = syncBackend ?? (firestore == null);
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final bool _syncBackend;

  String generateAttemptId() => _firestore.collection('quizAttemptIds').doc().id;

  Future<int?> getCurrentHearts() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    final doc = await _firestore.collection('users').doc(user.uid).get();
    if (!doc.exists) return null;
    return (doc.data()?['hearts'] as num?)?.toInt() ?? 0;
  }

  Future<void> _syncProfileToBackend() async {
    if (!_syncBackend) return;
    try {
      await AuthService(auth: _auth, firestore: _firestore)
          .syncCurrentUserToBackend();
    } catch (_) {}
  }

  /// Checks a single question answer against the PHP backend (`POST /api/quiz/check`)
  /// so `correct_answer` never needs to be exposed in `GET /api/questions`.
  Future<QuizCheckResult> checkAnswer(String questionId, dynamic answer) async {
    final res = await ApiService.post(
      'quiz/check',
      {
        'question_id': questionId,
        'answer': answer,
      },
      auth: true,
    );
    if (res['success'] != true || res['data'] is! Map<String, dynamic>) {
      throw Exception(res['error']?.toString() ??
          'Không kiểm tra được đáp án. Kiểm tra kết nối máy chủ.');
    }
    final data = res['data'] as Map<String, dynamic>;
    return QuizCheckResult(
      questionId: data['question_id']?.toString() ?? questionId,
      isCorrect: data['is_correct'] == true,
      correctAnswer: data['correct_answer'],
      displayAnswer: data['display_answer']?.toString() ?? '',
      explanation: data['explanation']?.toString() ?? '',
    );
  }

  /// Submits the full attempt to `POST /api/quiz/submit` for authoritative grading,
  /// mistake/SRS logging (`user_mistakes`), and daily analytics (`learning_stats`).
  Future<QuizSubmitResult> submitQuizToServer({
    required String attemptId,
    required int unitId,
    required String level,
    required List<Map<String, dynamic>> answers,
    bool forfeit = false,
  }) async {
    final res = await ApiService.post(
      'quiz/submit',
      {
        'attempt_id': attemptId,
        'unit_id': unitId,
        'cefr_level': CefrLevel.require(level),
        'answers': answers,
        if (forfeit) 'forfeit': true,
      },
      auth: true,
    );
    if (res['success'] != true || res['data'] is! Map<String, dynamic>) {
      throw Exception(res['error']?.toString() ??
          'Không nộp được bài lên máy chủ. Vui lòng thử lại.');
    }
    final data = res['data'] as Map<String, dynamic>;
    return QuizSubmitResult(
      correctCount: (data['correct_count'] as num?)?.toInt() ?? 0,
      totalQuestions: (data['total_questions'] as num?)?.toInt() ?? answers.length,
      accuracy: (data['accuracy'] as num?)?.toDouble() ?? 0.0,
      passed: data['passed'] == true,
      pointsEarned: (data['points_earned'] as num?)?.toInt() ?? 0,
      maxStreak: (data['max_streak'] as num?)?.toInt() ?? 0,
      alreadySubmitted: data['already_submitted'] == true,
    );
  }

  /// Logs an out-of-hearts failed attempt (`passed = false`, `points_earned = 0`)
  /// so the server records all wrong answers into `user_mistakes` (SRS & Hisubot)
  /// and failed attempt history in Admin analytics without granting points/streak.
  Future<void> recordForfeitAttempt({
    required String attemptId,
    required int unitId,
    required String level,
    required List<Map<String, dynamic>> answers,
  }) async {
    if (answers.isEmpty) return;
    try {
      await submitQuizToServer(
        attemptId: attemptId,
        unitId: unitId,
        level: level,
        answers: answers,
        forfeit: true,
      );
    } catch (_) {
      // Never block exiting Quiz if backend is transiently unreachable
    }
  }

  // 1. Kiểm tra Tim trước khi vào thi & Đồng bộ tim
  Future<bool> checkHeartAvailability() async {
    final user = _auth.currentUser;
    if (user == null) return false;

    final doc = await _firestore.collection('users').doc(user.uid).get();
    if (!doc.exists) return false;

    int currentHearts = doc.data()?['hearts'] ?? 0;

    if (currentHearts < 5) {
      currentHearts = await _calculateRegeneratedHearts(doc);
    }

    return currentHearts > 0;
  }

  // 2. Logic Hồi tim Offline (Khi mở lại App sau một khoảng thời gian)
  Future<int> _calculateRegeneratedHearts(DocumentSnapshot doc) async {
    final data = doc.data() as Map<String, dynamic>;
    int hearts = data['hearts'] ?? 0;
    Timestamp? lastUpdate = data['lastHeartUpdate'];

    if (lastUpdate == null || hearts >= 5) return hearts;

    final diff = DateTime.now().difference(lastUpdate.toDate());
    int heartsRecovered = (diff.inMinutes / 10).floor();

    if (heartsRecovered > 0) {
      int newHearts = (hearts + heartsRecovered).clamp(0, 5);
      await _firestore.collection('users').doc(doc.id).update({
        'hearts': newHearts,
        'lastHeartUpdate': newHearts < 5
            ? lastUpdate.toDate().add(Duration(minutes: heartsRecovered * 10))
            : null,
      });
      return newHearts;
    }
    return hearts;
  }

  // 3. Hồi 1 tim khi đồng hồ đếm ngược về 0
  Future<void> regenerateOneHeart() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final docRef = _firestore.collection('users').doc(user.uid);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) return;

      int currentHearts = snapshot.data()?['hearts'] ?? 0;

      if (currentHearts < 5) {
        int nextHearts = currentHearts + 1;
        transaction.update(docRef, {
          'hearts': nextHearts,
          'lastHeartUpdate': nextHearts < 5 ? DateTime.now() : null,
        });
      }
    });
  }

  // 4. MUA TIM BẰNG ĐIỂM
  Future<String> buyHearts(int cost, int amount) async {
    final user = _auth.currentUser;
    if (user == null) return "Lỗi người dùng";

    final docRef = _firestore.collection('users').doc(user.uid);

    try {
      final result = await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(docRef);
        if (!snapshot.exists) return "Lỗi dữ liệu";

        int currentPoints = snapshot.data()?['points'] ?? 0;
        int currentHearts = snapshot.data()?['hearts'] ?? 0;

        if (currentHearts >= 5) {
          return "Tim đã đầy rồi (5/5)!";
        }
        final int missingHearts = 5 - currentHearts;
        if (amount > missingHearts) {
          return "Bạn chỉ thiếu $missingHearts tim (tối đa 5 tim). Hãy chọn gói nhỏ hơn để không lãng phí điểm!";
        }
        if (currentPoints < cost) {
          return "Bạn chưa đủ điểm!";
        }

        int newHearts = (currentHearts + amount).clamp(0, 5);
        int newPoints = currentPoints - cost;

        dynamic lastHeartUpdate = snapshot.data()?['lastHeartUpdate'];
        if (newHearts < 5) {
          lastHeartUpdate ??= DateTime.now();
        } else {
          lastHeartUpdate = null;
        }

        transaction.update(docRef, {
          'points': newPoints,
          'hearts': newHearts,
          'lastHeartUpdate': lastHeartUpdate,
        });

        return "success";
      });
      if (result == "success") {
        unawaited(_syncProfileToBackend());
      }
      return result;
    } catch (e) {
      return "Giao dịch thất bại: $e";
    }
  }

  // 5. Đồng bộ tim ngay khi vừa mở App (HomeScreen initState)
  Future<void> syncOfflineHearts() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final doc = await _firestore.collection('users').doc(user.uid).get();
    if (doc.exists) await _calculateRegeneratedHearts(doc);
  }

  // 6. Trừ tim (Khi trả lời sai) — bảo lưu mốc hồi tim nếu đang hồi dở
  Future<void> deductHeart() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final docRef = _firestore.collection('users').doc(user.uid);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      int currentHearts = snapshot.data()?['hearts'] ?? 0;
      if (currentHearts > 0) {
        final existingTimer = snapshot.data()?['lastHeartUpdate'];
        transaction.update(docRef, {
          'hearts': currentHearts - 1,
          'lastHeartUpdate': existingTimer ?? DateTime.now(),
        });
      }
    });
  }

  // 7. Kết thúc bài thi: chấm điểm authoritative phía server (nếu có submittedAnswers),
  // lưu unitProgress + quizAttempts + points/streak + đồng bộ public leaderboard
  Future<QuizSubmitResult> finishQuiz(
    int pointsEarned,
    int unitId, {
    required String level,
    required int correctCount,
    required int totalQuestions,
    required String attemptId,
    List<Map<String, dynamic>>? submittedAnswers,
  }) async {
    final code = CefrLevel.require(level);
    if (totalQuestions < 1 ||
        correctCount < 0 ||
        correctCount > totalQuestions ||
        pointsEarned < 0 ||
        attemptId.isEmpty ||
        attemptId.contains('/')) {
      throw ArgumentError('Kết quả bài học không hợp lệ.');
    }
    final user = _auth.currentUser;
    if (user == null) throw StateError('Vui lòng đăng nhập.');

    int finalPoints = pointsEarned;
    int finalCorrect = correctCount;
    int finalTotal = totalQuestions;
    int finalMaxStreak = 0;

    if (submittedAnswers != null && submittedAnswers.isNotEmpty) {
      final serverRes = await submitQuizToServer(
        attemptId: attemptId,
        unitId: unitId,
        level: code,
        answers: submittedAnswers,
      );
      finalPoints = serverRes.pointsEarned;
      finalCorrect = serverRes.correctCount;
      finalTotal = serverRes.totalQuestions;
      finalMaxStreak = serverRes.maxStreak;
    }

    final docRef = _firestore.collection('users').doc(user.uid);
    final progressRef = docRef
        .collection('unitProgress')
        .doc(UnitProgress.documentId(unitId, code));
    final attemptRef = docRef.collection('quizAttempts').doc(attemptId);
    final leaderboardRef = _firestore.collection('leaderboard').doc(user.uid);

    final now = DateTime.now();
    final todayKey = DailyQuestService.dateKeyFor(now);
    final dailyQuestRef = docRef.collection('dailyQuests').doc(todayKey);
    final accuracy = finalCorrect / finalTotal;
    final passed = accuracy >= 0.7;

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      final progress = await transaction.get(progressRef);
      final attempt = await transaction.get(attemptRef);
      final existingQuest = await transaction.get(dailyQuestRef);
      if (attempt.exists) return;
      if (!snapshot.exists) throw StateError('Không tìm thấy hồ sơ học tập.');

      final bool isFirstTimeQuizPass =
          passed && progress.data()?['quizPassed'] != true;

      final previousBest =
          (progress.data()?['bestAccuracy'] as num?)?.toDouble() ?? 0;
      transaction.set(
          progressRef,
          {
            ...?progress.data(),
            'topicId': unitId,
            'cefrLevel': code,
            'quizPassed': progress.data()?['quizPassed'] == true || passed,
            'bestAccuracy': accuracy > previousBest ? accuracy : previousBest,
            'lastAccuracy': accuracy,
            'lastQuizAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true));
      if (isFirstTimeQuizPass) {
        final prevNewQuiz =
            (existingQuest.data()?['newQuizPassed'] as num?)?.toInt() ?? 0;
        if (existingQuest.exists) {
          transaction.update(dailyQuestRef, {
            'newQuizPassed': prevNewQuiz + 1,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else {
          transaction.set(dailyQuestRef, {
            'dateKey': todayKey,
            'newQuizPassed': 1,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
      transaction.set(attemptRef, {
        'topicId': unitId,
        'cefrLevel': code,
        'correctCount': finalCorrect,
        'totalQuestions': finalTotal,
        'pointsEarned': finalPoints,
        'completedAt': FieldValue.serverTimestamp(),
      });

      final data = snapshot.data() as Map<String, dynamic>;
      int currentPoints = (data['points'] as num?)?.toInt() ?? 0;
      int totalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
      int currentStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;
      final DateTime? lastLearnDate =
          StreakService.parseTimestamp(data['lastLearnDate']);

      final nextStreakRes = StreakService.computeNextStreak(
        currentStreak: currentStreak,
        lastLearnDate: lastLearnDate,
        now: now,
      );
      final int newStreak = nextStreakRes.nextStreak;

      final nextTotalPoints = totalPoints + finalPoints;
      final userUpdate = <String, dynamic>{
        'points': currentPoints + finalPoints,
        'totalPoints': nextTotalPoints,
        'dayStreak': newStreak,
        'lastLearnDate': now,
      };
      if (passed) {
        userUpdate['learnedUnits'] = FieldValue.arrayUnion([unitId]);
      }
      transaction.update(docRef, userUpdate);

      // Keep public leaderboard collection synced atomically without leaking PII
      final lbPayload = <String, dynamic>{
        'uid': user.uid,
        'name': (data['name'] as String?) ?? 'Người học HisuESL',
        'totalPoints': nextTotalPoints,
        'dayStreak': newStreak,
        'level': code,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (data['avatarUrl'] != null) {
        lbPayload['avatarUrl'] = data['avatarUrl'];
      }
      transaction.set(leaderboardRef, lbPayload, SetOptions(merge: true));
    });

    // Run profile sync (dayStreak) in background so finish dialog opens faster
    unawaited(_syncProfileToBackend());

    return QuizSubmitResult(
      correctCount: finalCorrect,
      totalQuestions: finalTotal,
      accuracy: accuracy,
      passed: passed,
      pointsEarned: finalPoints,
      maxStreak: finalMaxStreak,
    );
  }
}
