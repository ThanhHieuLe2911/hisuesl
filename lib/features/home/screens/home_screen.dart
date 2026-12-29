// File: lib/features/home/screens/home_screen.dart

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/core/services/streak_service.dart';
import 'package:hisuesl/widgets/app_stat_pill.dart';
import 'package:hisuesl/widgets/app_bottom_sheet.dart';
import 'package:hisuesl/widgets/streak_dialogs.dart';
import 'package:hisuesl/features/learn/screens/learn_screen.dart';
import 'package:hisuesl/features/home/screens/profile_screen.dart';
import 'package:hisuesl/features/home/services/achievement_service.dart';
import 'package:hisuesl/features/home/services/daily_quest_service.dart';
import 'package:hisuesl/features/learn/models/topic_model.dart';
import 'package:hisuesl/features/learn/screens/flashcard_screen.dart';
import 'package:hisuesl/features/learn/services/level_progression_service.dart';
import 'package:hisuesl/features/learn/services/topic_service.dart';
import 'package:hisuesl/features/srs/models/srs_item.dart';
import 'package:hisuesl/features/srs/screens/srs_overview_screen.dart';
import 'package:hisuesl/features/srs/services/srs_service.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import '../../learn/widgets/level_topics_view.dart';
import 'package:hisuesl/features/learn/screens/quiz_screen.dart';
import 'package:hisuesl/features/learn/services/quiz_service.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import '../widgets/heart_shop_sheet.dart';
import '../../leaderboard/screens/leaderboard_screen.dart';
import '../../chatbot/screens/hisubot_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  final QuizService _quizService = QuizService();
  final StreakService _streakService = StreakService();
  final AchievementService _achievementService = AchievementService();
  final DailyQuestService _dailyQuestService = DailyQuestService();
  bool _checkingStreak = false;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSub;
  StreamSubscription<DailyQuestProgressSnapshot>? _dailyQuestSub;
  String _dailyQuestDateKey = DailyQuestService.dateKeyFor();
  int _claimableAchievements = 0;
  int _claimableDailyQuests = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _quizService.syncOfflineHearts();
    AuthService().syncCurrentUserToBackend();
    _checkExpiredStreak();
    _listenClaimableRewards();
  }

  void _listenClaimableRewards() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    _userSub = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((doc) {
      final data = doc.data();
      if (data == null || !mounted) return;
      final count = _achievementService.countClaimable(data);
      if (count != _claimableAchievements) {
        setState(() => _claimableAchievements = count);
      }
    }, onError: (_) {});

    _bindDailyQuestStream(user.uid);
  }

  void _bindDailyQuestStream(String uid) {
    _dailyQuestSub?.cancel();
    _dailyQuestDateKey = DailyQuestService.dateKeyFor();
    _dailyQuestSub = _dailyQuestService.watchToday(uid: uid).listen((snap) {
      if (!mounted) return;
      final count = DailyQuestService.countClaimable(snap);
      if (count != _claimableDailyQuests) {
        setState(() => _claimableDailyQuests = count);
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _userSub?.cancel();
    _dailyQuestSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _quizService.syncOfflineHearts();
      _checkExpiredStreak();
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && DailyQuestService.dateKeyFor() != _dailyQuestDateKey) {
        _bindDailyQuestStream(user.uid);
      }
    }
  }

  Future<void> _checkExpiredStreak() async {
    if (_checkingStreak) return;
    _checkingStreak = true;
    try {
      // 1. Update separate daily login streak (for login-streak achievements)
      await _streakService.recordDailyLogin();

      // 2. Check & reset expired learning streak (Duolingo model: requires learning activity)
      final res = await _streakService.checkAndResetExpiredStreak();
      if (res.wasReset && res.previousStreak > 0 && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            showStreakBrokenDialog(
              context,
              previousStreak: res.previousStreak,
            );
          }
        });
      }
    } finally {
      _checkingStreak = false;
    }
  }

  // --- CẬP NHẬT LIST MÀN HÌNH ---
  late final List<Widget> _screens = [
    PathView(onOpenVocabTab: () => setState(() => _selectedIndex = 1)),
    const LearnScreen(),
    const LeaderboardScreen(), // Màn hình Bảng xếp hạng
    const ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(index: _selectedIndex, children: _screens),

      // --- NÚT CHATBOT HISUBOT ---
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const HisubotScreen()),
          );
        },
        backgroundColor: Colors.white,
        tooltip: 'Chat với Hisubot',
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: const Icon(Icons.smart_toy_rounded,
            color: Colors.blueAccent, size: 32),
      ),
      // ---------------------------------------

      bottomNavigationBar: Container(
        decoration: BoxDecoration(
            border:
                Border(top: BorderSide(color: Colors.grey.shade300, width: 2))),
        child: BottomNavigationBar(
          backgroundColor: Colors.white,
          elevation: 0,
          selectedItemColor: AppColors.primary,
          unselectedItemColor: Colors.grey.shade400,
          currentIndex: _selectedIndex,
          type: BottomNavigationBarType.fixed,
          selectedLabelStyle: GoogleFonts.dongle(
              fontSize: 20, height: 1.0, fontWeight: FontWeight.bold),
          unselectedLabelStyle: GoogleFonts.dongle(fontSize: 20, height: 1.0),
          onTap: (index) => setState(() => _selectedIndex = index),
          items: [
            const BottomNavigationBarItem(
                icon: Icon(Icons.home_rounded), label: "Hành trình"),
            const BottomNavigationBarItem(
                icon: Icon(Icons.menu_book_rounded), label: "Từ vựng"),
            const BottomNavigationBarItem(
                icon: Icon(Icons.emoji_events_rounded), label: "Xếp hạng"),
            BottomNavigationBarItem(
                icon: _buildProfileNavIcon(), label: "Hồ sơ"),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileNavIcon() {
    final pendingCount = _claimableAchievements + _claimableDailyQuests;
    if (pendingCount <= 0) {
      return const Icon(Icons.person_rounded);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Icon(Icons.person_rounded),
        Positioned(
          right: -6,
          top: -4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
            decoration: BoxDecoration(
              color: Colors.redAccent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Text(
              pendingCount > 9 ? '9+' : '$pendingCount',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
                height: 1.1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class PathView extends StatefulWidget {
  final VoidCallback? onOpenVocabTab;

  const PathView({super.key, this.onOpenVocabTab});

  @override
  State<PathView> createState() => _PathViewState();
}

class _PathViewState extends State<PathView> {
  final LevelProgressionService _progressionService = LevelProgressionService();
  final SrsService _srsService = SrsService();
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _userStream;
  SrsSummary? _srsSummary;
  bool _openingChest = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _userStream = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots();
      _loadSrsSummary();
    }
  }

  Future<void> _loadSrsSummary() async {
    try {
      final res = await _srsService.fetchQueue(limit: 1);
      if (mounted) {
        setState(() => _srsSummary = res.summary);
      }
      await _srsService.syncSrsReminderNotification(res.summary);
    } catch (_) {
      // Keep PathView smooth if backend is transiently unreachable
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const Center(child: Text("Vui lòng đăng nhập"));

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _userStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data!.data();
        final int hearts = data?['hearts'] ?? 0;
        final int points = data?['points'] ?? 0;
        final int rawStreak = (data?['dayStreak'] as num?)?.toInt() ?? 0;
        final streakSnapshot = StreakService.evaluate(
          rawStreak: rawStreak,
          lastLearnDate: StreakService.parseTimestamp(data?['lastLearnDate']),
        );
        final Timestamp? lastHeartUpdate = data?['lastHeartUpdate'];
        final Set<String> claimedChests =
            ((data?['claimedLevelChests'] as List?) ?? const [])
                .map((e) => e.toString())
                .toSet();

        void openHeartShop() {
          AppBottomSheet.show(
            context: context,
            builder: (ctx) => HeartShopSheet(
              currentPoints: points,
              currentHearts: hearts,
              lastHeartUpdate: lastHeartUpdate,
            ),
          );
        }

        return SafeArea(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16.0, vertical: 24.0),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(24.0),
                    bottomRight: Radius.circular(24.0),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withValues(alpha: 0.15),
                      blurRadius: 10.0,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    GestureDetector(
                        onTap: openHeartShop,
                        child: HeartTimer(
                            hearts: hearts, lastUpdate: lastHeartUpdate)),
                    AppStatPill(
                      icon: Icons.local_fire_department_rounded,
                      value: '${streakSnapshot.effectiveStreak}',
                      color: switch (streakSnapshot.visualState) {
                        StreakVisualState.activeToday => AppColors.streak,
                        StreakVisualState.pendingToday =>
                          Colors.orange.shade400,
                        StreakVisualState.inactive => Colors.grey.shade500,
                      },
                      borderColor: switch (streakSnapshot.visualState) {
                        StreakVisualState.activeToday => Colors.orange.shade300,
                        StreakVisualState.pendingToday =>
                          Colors.orange.shade200,
                        StreakVisualState.inactive => Colors.grey.shade300,
                      },
                      backgroundColor: streakSnapshot.visualState ==
                              StreakVisualState.activeToday
                          ? Colors.orange.shade50
                          : Colors.white,
                      showAlertDot: streakSnapshot.visualState ==
                          StreakVisualState.pendingToday,
                      onTap: () => showStreakStatusDialog(
                        context,
                        snapshot: streakSnapshot,
                      ),
                    ),
                    AppStatPill(
                        icon: Icons.emoji_events_rounded,
                        value: "$points",
                        color: AppColors.trophy,
                        onTap: openHeartShop),
                  ],
                ),
              ),
              if (_srsSummary != null && _srsSummary!.activeCount > 0)
                _buildSrsReviewCard(context, _srsSummary!, hearts),
              Expanded(
                child: LevelTopicsView(
                  withVocabulary: false,
                  builder: (context, level, topics, progress) {
                    return Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        Positioned.fill(
                          child: Center(
                            child: Container(
                              width: 12,
                              color: Colors.grey.shade200,
                            ),
                          ),
                        ),
                        ListView.builder(
                          padding: const EdgeInsets.only(top: 40, bottom: 100),
                          itemCount: topics.length + 1,
                          itemBuilder: (context, index) {
                            if (index == topics.length) {
                              int completedCount = 0;
                              for (int i = 0; i < topics.length; i++) {
                                if (LevelProgressionService.isUnitCompleted(
                                    topics, i, progress)) {
                                  completedCount++;
                                }
                              }
                              return _buildChestNode(
                                context,
                                level: level,
                                topics: topics,
                                completedCount: completedCount,
                                isClaimed: claimedChests.contains(level),
                              );
                            }

                            final topic = topics[index];
                            final bool isVocabUnlocked =
                                LevelProgressionService.isVocabularyUnlocked(
                              topics,
                              index,
                              progress,
                            );
                            final bool isQuizUnlocked =
                                LevelProgressionService.isQuizUnlocked(
                              topics,
                              index,
                              progress,
                            );
                            final bool isCompleted =
                                LevelProgressionService.isUnitCompleted(
                              topics,
                              index,
                              progress,
                            );
                            final TopicModel? prevTopic =
                                LevelProgressionService.previousTopicOf(
                              topics,
                              index,
                            );

                            return _buildUnitNodeEnhanced(
                              context,
                              topic: topic,
                              isVocabUnlocked: isVocabUnlocked,
                              isQuizUnlocked: isQuizUnlocked,
                              isCompleted: isCompleted,
                              prevTopic: prevTopic,
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSrsReviewCard(
      BuildContext context, SrsSummary summary, int hearts) {
    final bool hasDue = summary.dueCount > 0;
    final Color accent = hasDue ? Colors.indigo : Colors.teal;
    final Color bg = hasDue ? Colors.indigo.shade50 : Colors.teal.shade50;
    final Color border =
        hasDue ? Colors.indigo.shade200 : Colors.teal.shade200;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border, width: 1.5),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child:
                  Icon(Icons.psychology_alt_rounded, color: accent, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Ôn lại câu sai',
                    style: GoogleFonts.dongle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: accent,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hasDue
                        ? (hearts < 5 && summary.canRecoverHeart
                            ? '${summary.dueCount} câu cần ôn hôm nay • Hồi +1 tim ♥'
                            : '${summary.dueCount} câu cần ôn hôm nay • Không mất tim')
                        : (summary.nextDueAt != null
                            ? 'Đã xong hôm nay • Nhắc lại sau ${summary.daysUntilNextDue()} ngày'
                            : 'Đã xong hôm nay • ${summary.upcomingCount} câu chờ lịch'),
                    style: GoogleFonts.dongle(
                      fontSize: 19,
                      color: Colors.grey.shade700,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                elevation: 0,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () {
                Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SrsOverviewScreen(
                      forHeartRecovery: hearts < 5 && summary.canRecoverHeart,
                    ),
                  ),
                ).then((_) => _loadSrsSummary());
              },
              child: Text(
                hasDue ? 'ÔN NGAY' : 'ÔN THÊM',
                style: GoogleFonts.dongle(
                  fontSize: 22,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  height: 1.0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- WIDGET UNIT ĐẸP HƠN ---
  Widget _buildUnitNodeEnhanced(
    BuildContext context, {
    required TopicModel topic,
    required bool isVocabUnlocked,
    required bool isQuizUnlocked,
    required bool isCompleted,
    required TopicModel? prevTopic,
  }) {
    final bool isUnlocked = isQuizUnlocked;
    Color baseColor = isUnlocked ? topic.color : Colors.grey.shade400;
    Color shadowColor = isUnlocked
        ? HSLColor.fromColor(baseColor).withLightness(0.4).toColor()
        : Colors.grey.shade600;

    return Container(
      margin: const EdgeInsets.only(bottom: 40),
      child: Column(
        children: [
          GestureDetector(
            onTap: () {
              if (!isVocabUnlocked && prevTopic != null) {
                _showPrerequisiteLockedDialog(context, prevTopic);
                return;
              }
              if (topic.questionCount == 0) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(
                        'Chưa có bài kiểm tra ${topic.cefrLevel} cho chủ đề này.')));
                return;
              }
              if (isUnlocked) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        QuizScreen(unitId: topic.id, level: topic.cefrLevel!),
                  ),
                ).then((_) => _loadSrsSummary());
              } else {
                _showNeedVocabDialog(context, topic);
              }
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: shadowColor,
                    shape: BoxShape.circle,
                  ),
                ),
                Container(
                  width: 90,
                  height: 82,
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: isUnlocked ? Colors.white : baseColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: baseColor, width: 4),
                  ),
                  child: Center(
                    child: isUnlocked
                        ? Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Image.asset(topic.imagePath,
                                fit: BoxFit.contain),
                          )
                        : const Icon(Icons.lock_rounded,
                            color: Colors.white54, size: 36),
                  ),
                ),
                if (isCompleted)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                          color: Colors.amber,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(color: Colors.black26, blurRadius: 4)
                          ]),
                      child: const Icon(Icons.star_rounded,
                          color: Colors.white, size: 16),
                    ),
                  )
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              color: isUnlocked ? baseColor : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text("UNIT ${topic.id}",
                style: GoogleFonts.dongle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: isUnlocked ? Colors.white : Colors.grey.shade600,
                    height: 1.0)),
          ),
          Text(topic.title,
              style: GoogleFonts.dongle(
                  fontSize: 22, color: Colors.grey.shade600, height: 1.0)),
        ],
      ),
    );
  }

  Future<void> _openFlashcardForTopic(
      BuildContext context, TopicModel topic) async {
    final level = topic.cefrLevel;
    if (level == null) {
      widget.onOpenVocabTab?.call();
      return;
    }
    try {
      final fullTopic =
          await TopicService().getTopicById(topic.id, level: level);
      if (!context.mounted) return;
      if (fullTopic != null && fullTopic.vocabularies.isNotEmpty) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => FlashcardScreen(topic: fullTopic)),
        );
        return;
      }
    } catch (_) {}
    if (context.mounted) {
      widget.onOpenVocabTab?.call();
    }
  }

  void _showNeedVocabDialog(BuildContext context, TopicModel topic) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.menu_book_rounded,
                  size: 56, color: AppColors.primary),
              const SizedBox(height: 12),
              Text(
                'Chưa mở bài kiểm tra',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Hãy học xong từ vựng "${topic.title}" để mở khóa bài kiểm tra này.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 23,
                  color: Colors.grey.shade700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openFlashcardForTopic(context, topic);
                  },
                  child: Text(
                    'HỌC TỪ VỰNG NGAY',
                    style: GoogleFonts.dongle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'Đóng',
                  style: GoogleFonts.dongle(
                    fontSize: 22,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPrerequisiteLockedDialog(
      BuildContext context, TopicModel prevTopic) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded,
                  size: 56, color: Colors.grey),
              const SizedBox(height: 12),
              Text(
                'Chủ đề đang khóa',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Hoàn thành bài kiểm tra Unit ${prevTopic.id} - ${prevTopic.title} trước để mở khóa chủ đề này.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 23,
                  color: Colors.grey.shade700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    'ĐÃ HIỂU',
                    style: GoogleFonts.dongle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChestNode(
    BuildContext context, {
    required String level,
    required List<TopicModel> topics,
    required int completedCount,
    required bool isClaimed,
  }) {
    final totalCount = topics.length;
    final bool isReady = totalCount > 0 && completedCount >= totalCount;
    final String badgeText = isReady
        ? (isClaimed ? 'Đã mở ($level)' : 'MỞ RƯƠNG!')
        : '$completedCount/$totalCount chủ đề';

    return GestureDetector(
      onTap: () => _handleChestTap(
        context,
        level: level,
        topics: topics,
        completedCount: completedCount,
        isClaimed: isClaimed,
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 50, top: 20),
        child: Column(
          children: [
            SizedBox(
              width: 92,
              height: 92,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: isReady
                          ? Colors.amber.shade800
                          : Colors.grey.shade500,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: isReady
                              ? const Color(0xFFFFA000)
                              : Colors.grey.shade400,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 84,
                    height: 76,
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isReady ? Colors.amber : Colors.grey.shade300,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isClaimed
                          ? Icons.workspace_premium_rounded
                          : Icons.card_giftcard_rounded,
                      size: 42,
                      color: isReady ? Colors.white : Colors.grey.shade600,
                    ),
                  ),
                  if (isReady && !isClaimed)
                    Positioned(
                      top: 0,
                      right: 2,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.auto_awesome,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              decoration: BoxDecoration(
                color: isReady
                    ? (isClaimed ? Colors.green.shade100 : Colors.amber.shade100)
                    : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                badgeText,
                style: GoogleFonts.dongle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: isReady
                      ? (isClaimed
                          ? Colors.green.shade800
                          : Colors.amber.shade900)
                      : Colors.grey.shade700,
                  height: 1.0,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              CefrLevel.nextLevel(level) != null
                  ? 'Rương lên cấp ${CefrLevel.nextLevel(level)}'
                  : 'Rương tốt nghiệp $level',
              style: GoogleFonts.dongle(
                fontSize: 21,
                color: Colors.grey.shade600,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleChestTap(
    BuildContext context, {
    required String level,
    required List<TopicModel> topics,
    required int completedCount,
    required bool isClaimed,
  }) async {
    if (_openingChest) return;
    final totalCount = topics.length;
    final nextLevel = CefrLevel.nextLevel(level);
    final bonus = CefrLevel.bonusForChest(level);

    if (totalCount == 0 || completedCount < totalCount) {
      final percent =
          totalCount == 0 ? 0.0 : (completedCount / totalCount).clamp(0.0, 1.0);
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.card_giftcard_rounded,
                    size: 64, color: Colors.amber),
                const SizedBox(height: 12),
                Text(
                  'Rương thưởng $level',
                  style: GoogleFonts.dongle(
                    fontSize: 36,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  nextLevel != null
                      ? 'Hoàn thành bài kiểm tra tất cả chủ đề $level để nhận +$bonus điểm thưởng và mở khóa lộ trình $nextLevel nhé!'
                      : 'Hoàn thành bài kiểm tra tất cả chủ đề $level để nhận +$bonus điểm thưởng tốt nghiệp toàn khóa học!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                    fontSize: 24,
                    color: Colors.grey.shade700,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 16),
                LinearPercentIndicator(
                  lineHeight: 14,
                  percent: percent,
                  backgroundColor: Colors.grey.shade200,
                  progressColor: Colors.amber,
                  barRadius: const Radius.circular(8),
                  center: Text(
                    '$completedCount/$totalCount',
                    style: GoogleFonts.dongle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                      height: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      'TIẾP TỤC HỌC',
                      style: GoogleFonts.dongle(
                        fontSize: 26,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    setState(() => _openingChest = true);
    try {
      final result = await _progressionService.claimChestAndLevelUp(
        currentLevel: level,
        requiredTopicIds: topics.map((t) => t.id).toList(),
      );
      if (!mounted) return;
      if (!result.unlocked) {
        ScaffoldMessenger.of(this.context).showSnackBar(
          SnackBar(
            content: Text(
              'Bạn đã hoàn thành ${result.completedCount}/${result.totalCount} chủ đề $level.',
            ),
          ),
        );
        return;
      }

      showDialog(
        context: this.context,
        barrierDismissible: false,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.amber, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.amber.withValues(alpha: 0.3),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.emoji_events_rounded,
                    size: 76, color: Colors.amber),
                const SizedBox(height: 12),
                Text(
                  result.nextLevel != null
                      ? 'CHÚC MỪNG LÊN CẤP ${result.nextLevel}!'
                      : 'CHÚC MỪNG TỐT NGHIỆP!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                    fontSize: 38,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 8),
                if (result.bonusAwarded > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '+${result.bonusAwarded} điểm thưởng',
                      style: GoogleFonts.dongle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.amber.shade900,
                        height: 1.0,
                      ),
                    ),
                  )
                else
                  Text(
                    'Bạn đã nhận thưởng rương $level trước đó',
                    style: GoogleFonts.dongle(
                      fontSize: 22,
                      color: Colors.grey.shade600,
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  result.nextLevel != null
                      ? 'Lộ trình ${CefrLevel.labelOf(result.nextLevel!)} đã sẵn sàng! Toàn bộ tiến độ $level của bạn vẫn được lưu giữ an toàn.'
                      : 'Bạn đã chinh phục trọn bộ chương trình CEFR từ A1 đến B2 trên HisuESL!',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                    fontSize: 24,
                    color: Colors.grey.shade700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(
                      result.nextLevel != null ? 'BẮT ĐẦU ${result.nextLevel}!' : 'TUYỆT VỜI!',
                      style: GoogleFonts.dongle(
                        fontSize: 28,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(this.context).showSnackBar(
          SnackBar(content: Text('Chưa mở được rương thưởng: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingChest = false);
    }
  }
}

// --- GIỮ NGUYÊN HeartTimer CŨ ---
class HeartTimer extends StatefulWidget {
  final int hearts;
  final Timestamp? lastUpdate;
  const HeartTimer({super.key, required this.hearts, this.lastUpdate});
  @override
  State<HeartTimer> createState() => _HeartTimerState();
}

class _HeartTimerState extends State<HeartTimer> {
  Timer? _timer;
  String _timeString = "";
  final QuizService _quizService = QuizService();

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(HeartTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hearts != oldWidget.hearts ||
        widget.lastUpdate != oldWidget.lastUpdate) _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.hearts >= 5 || widget.lastUpdate == null) {
      if (mounted) setState(() => _timeString = "");
      return;
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final diff = widget.lastUpdate!
          .toDate()
          .add(const Duration(minutes: 10))
          .difference(DateTime.now());
      if (diff.isNegative) {
        timer.cancel();
        _quizService.regenerateOneHeart();
      } else {
        setState(() {
          _timeString =
              "${diff.inMinutes.remainder(60).toString().padLeft(2, '0')}:${diff.inSeconds.remainder(60).toString().padLeft(2, '0')}";
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade300, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.favorite_rounded, color: AppColors.heart, size: 24),
          const SizedBox(width: 8),
          Text(
            "${widget.hearts}",
            style: GoogleFonts.dongle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.heart,
              height: 1.0,
            ),
          ),
          if (widget.hearts < 5 && _timeString.isNotEmpty)
            Text(
              " ($_timeString)",
              style: GoogleFonts.dongle(fontSize: 20, color: Colors.grey),
            ),
        ],
      ),
    );
  }
}
