import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/core/services/streak_service.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/auth/screens/login_screen.dart';
import 'package:hisuesl/features/home/services/achievement_service.dart';
import 'package:hisuesl/features/home/services/daily_quest_service.dart';
import 'package:hisuesl/widgets/app_bottom_sheet.dart';
import 'package:hisuesl/widgets/user_avatar.dart';
import 'edit_profile_screen.dart';
import 'package:hisuesl/core/services/notification_service.dart';

class ProfileScreen extends StatefulWidget {
  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final AchievementService? achievementService;
  final DailyQuestService? dailyQuestService;

  const ProfileScreen({
    super.key,
    this.firestore,
    this.auth,
    this.achievementService,
    this.dailyQuestService,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final FirebaseFirestore _firestore =
      widget.firestore ?? FirebaseFirestore.instance;
  late final FirebaseAuth _auth = widget.auth ?? FirebaseAuth.instance;
  late final AchievementService _achievementService =
      widget.achievementService ??
          AchievementService(firestore: _firestore, auth: _auth);
  late final DailyQuestService _dailyQuestService =
      widget.dailyQuestService ??
          DailyQuestService(firestore: _firestore, auth: _auth);

  Stream<DocumentSnapshot<Map<String, dynamic>>>? _userStream;
  Stream<DailyQuestProgressSnapshot>? _dailyQuestStream;
  String _dailyQuestDateKey = DailyQuestService.dateKeyFor();
  final Set<String> _claimingIds = {};

  // --- BIẾN CÀI ĐẶT ---
  bool _isSoundEnabled = true;
  bool _isReminderEnabled = false;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 20, minute: 0);

  @override
  void initState() {
    super.initState();
    final user = _auth.currentUser;
    if (user != null) {
      _userStream = _firestore.collection('users').doc(user.uid).snapshots();
      _dailyQuestStream = _dailyQuestService.watchToday(uid: user.uid);
    }
    _loadSettings();
  }

  void _ensureTodayQuestStream(String uid) {
    final todayKey = DailyQuestService.dateKeyFor();
    if (todayKey != _dailyQuestDateKey) {
      _dailyQuestDateKey = todayKey;
      _dailyQuestStream = _dailyQuestService.watchToday(uid: uid);
    }
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isSoundEnabled = prefs.getBool('isSoundEnabled') ?? true;
      _isReminderEnabled = prefs.getBool('isReminderEnabled') ??
          prefs.containsKey('reminderHour');
      final int hour = prefs.getInt('reminderHour') ?? 20;
      final int minute = prefs.getInt('reminderMinute') ?? 0;
      _reminderTime = TimeOfDay(hour: hour, minute: minute);
    });
  }

  Future<void> _toggleSound(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isSoundEnabled', value);
    if (mounted) setState(() => _isSoundEnabled = value);
  }

  Future<void> _toggleReminder(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isReminderEnabled', enabled);
    if (enabled) {
      await prefs.setInt('reminderHour', _reminderTime.hour);
      await prefs.setInt('reminderMinute', _reminderTime.minute);
      await NotificationService().scheduleDailyNotification(
        _reminderTime.hour,
        _reminderTime.minute,
      );
    } else {
      await NotificationService().cancelAll();
    }
    if (!mounted) return;
    setState(() => _isReminderEnabled = enabled);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enabled
              ? "Đã bật nhắc nhở học tập lúc ${_formatTime(_reminderTime)}!"
              : "Đã tắt thông báo nhắc nhở học tập.",
          style: GoogleFonts.dongle(fontSize: 24, color: Colors.white),
        ),
        backgroundColor: enabled ? AppColors.primary : Colors.grey.shade700,
      ),
    );
  }

  void _showLevelInfoSheet(String currentLevel) {
    final benchmark = CefrLevel.benchmarkOf(currentLevel);
    if (benchmark == null) return;
    final nextCode = CefrLevel.nextLevel(benchmark.code);

    AppBottomSheet.show(
      context: context,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetCtx).size.height * 0.82,
          ),
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: AppBottomSheet.handleBar(width: 48)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        benchmark.code,
                        style: GoogleFonts.dongle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1.0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            benchmark.title,
                            style: GoogleFonts.dongle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textMain,
                              height: 1.0,
                            ),
                          ),
                          Text(
                            "Khung năng lực ngoại ngữ CEFR",
                            style: GoogleFonts.dongle(
                              fontSize: 21,
                              color: AppColors.primary,
                              height: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  benchmark.summary,
                  style: GoogleFonts.dongle(
                    fontSize: 23,
                    color: Colors.grey.shade700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  "Quy đổi chứng chỉ tham chiếu",
                  style: GoogleFonts.dongle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMain,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    children: [
                      _buildCertRow("IELTS", benchmark.ielts),
                      Divider(height: 14, color: Colors.blue.shade100),
                      _buildCertRow("TOEIC", benchmark.toeic),
                      Divider(height: 14, color: Colors.blue.shade100),
                      _buildCertRow("TOEFL iBT", benchmark.toeflIbt),
                      Divider(height: 14, color: Colors.blue.shade100),
                      _buildCertRow("Cambridge", benchmark.cambridge),
                      Divider(height: 14, color: Colors.blue.shade100),
                      _buildCertRow("VSTEP", benchmark.vstep),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  "Năng lực ở trình độ ${benchmark.code}",
                  style: GoogleFonts.dongle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMain,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                ...benchmark.skills.map(
                  (skill) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 3),
                          child: Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: Colors.green,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            skill,
                            style: GoogleFonts.dongle(
                              fontSize: 22,
                              color: Colors.grey.shade800,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.emoji_events_rounded,
                          color: Colors.amber, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          nextCode != null
                              ? "Hoàn thành 100% bài kiểm tra các chủ đề ${benchmark.code} và mở Rương thưởng cuối lộ trình để chính thức lên cấp $nextCode nhé!"
                              : "Bạn đang ở trình độ cao nhất (${benchmark.code}) trong lộ trình hiện tại của HisuESL!",
                          style: GoogleFonts.dongle(
                            fontSize: 22,
                            color: Colors.amber.shade900,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onPressed: () => Navigator.pop(sheetCtx),
                    child: Text(
                      "ĐÃ HIỂU",
                      style: GoogleFonts.dongle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCertRow(String certName, String equivalentScore) {
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            certName,
            style: GoogleFonts.dongle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
              color: Colors.blueGrey.shade700,
              height: 1.0,
            ),
          ),
        ),
        Expanded(
          child: Text(
            equivalentScore,
            textAlign: TextAlign.right,
            style: GoogleFonts.dongle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
              height: 1.0,
            ),
          ),
        ),
      ],
    );
  }

  // --- HÀM CHỌN GIỜ HIỆN ĐẠI (CUPERTINO STYLE) ---
  void _showModernTimePicker() {
    TimeOfDay pendingReminderTime = _reminderTime;

    AppBottomSheet.show(
      context: context,
      builder: (BuildContext builder) {
        return Container(
          height: 300,
          padding: const EdgeInsets.only(top: 10),
          color: Colors.white,
          child: Column(
            children: [
              AppBottomSheet.handleBar(width: 50),
              const SizedBox(height: 20),

              Text("Chọn giờ nhắc nhở", style: GoogleFonts.dongle(fontSize: 30, fontWeight: FontWeight.bold, color: AppColors.primary, height: 1.0)),

              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  use24hFormat: true,
                  initialDateTime: DateTime(2024, 1, 1, pendingReminderTime.hour, pendingReminderTime.minute),
                  onDateTimeChanged: (DateTime newDate) {
                    pendingReminderTime = TimeOfDay(hour: newDate.hour, minute: newDate.minute);
                  },
                ),
              ),

              Padding(
                padding: const EdgeInsets.all(20),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('isReminderEnabled', true);
                      await prefs.setInt('reminderHour', pendingReminderTime.hour);
                      await prefs.setInt('reminderMinute', pendingReminderTime.minute);

                      await NotificationService().scheduleDailyNotification(
                          pendingReminderTime.hour,
                          pendingReminderTime.minute,
                      );

                      if (mounted) {
                        setState(() {
                          _isReminderEnabled = true;
                          _reminderTime = pendingReminderTime;
                        });
                        if (builder.mounted) Navigator.pop(builder);
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text("Đã đặt nhắc nhở lúc ${_formatTime(pendingReminderTime)}!", style: GoogleFonts.dongle(fontSize: 24, color: Colors.white)),
                          backgroundColor: AppColors.primary,
                        ));
                      }
                    },
                    child: Text("XÁC NHẬN", style: GoogleFonts.dongle(fontSize: 28, color: Colors.white)),
                  ),
                ),
              )
            ],
          ),
        );
      },
    );
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final min = time.minute.toString().padLeft(2, '0');
    return "$hour:$min";
  }

  String _getRankTitle(int points) {
    if (points <= 500) return "🛡️ Tân Binh Khởi Nguyên";
    if (points <= 2000) return "⚔️ Dũng Sĩ Tinh Anh";
    if (points <= 5000) return "📜 Bậc Thầy Thông Thái";
    if (points <= 10000) return "🌪️ Đại Tướng Chinh Phạt";
    if (points <= 20000) return "🔥 Chiến Thần Bất Bại";
    return "👑 Tượng Đài Bất Diệt";
  }

  List<dynamic> _getRankProgress(int points) {
    if (points <= 500) return [points, 500, points / 500];
    if (points <= 2000) return [points - 500, 1500, (points - 500) / 1500];
    if (points <= 5000) return [points - 2000, 3000, (points - 2000) / 3000];
    if (points <= 10000) return [points - 5000, 5000, (points - 5000) / 5000];
    if (points <= 20000) return [points - 10000, 10000, (points - 10000) / 10000];
    return [1, 1, 1.0];
  }

  Future<void> _handleClaimDailyQuest(DailyQuest quest) async {
    if (_claimingIds.contains(quest.id)) return;
    setState(() => _claimingIds.add(quest.id));
    try {
      final result = await _dailyQuestService.claimDailyQuest(quest.id);
      if (!mounted) return;
      if (result.claimed && result.rewardPoints > 0) {
        _showRewardClaimedDialog(result.title, result.rewardPoints);
      } else if (result.alreadyClaimed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bạn đã nhận thưởng nhiệm vụ này rồi.',
              style: GoogleFonts.dongle(fontSize: 23, color: Colors.white),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Không thể nhận thưởng lúc này. Vui lòng thử lại.',
              style: GoogleFonts.dongle(fontSize: 23, color: Colors.white),
            ),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _claimingIds.remove(quest.id));
    }
  }

  Future<void> _handleClaimAchievement(Achievement ach) async {
    if (_claimingIds.contains(ach.id)) return;
    setState(() => _claimingIds.add(ach.id));
    try {
      final result = await _achievementService.claimAchievement(ach.id);
      if (!mounted) return;
      if (result.claimed && result.rewardPoints > 0) {
        _showRewardClaimedDialog(result.title, result.rewardPoints);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Không thể nhận thưởng lúc này. Vui lòng thử lại.',
              style: GoogleFonts.dongle(fontSize: 23, color: Colors.white),
            ),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _claimingIds.remove(ach.id));
    }
  }

  void _showRewardClaimedDialog(String title, int rewardPoints) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.amber.shade300, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: Colors.amber.withValues(alpha: 0.25),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.emoji_events_rounded,
                  size: 72, color: Colors.amber),
              const SizedBox(height: 10),
              Text(
                'Nhận thưởng thành công!',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 34,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                title,
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 25,
                  color: Colors.grey.shade700,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.amber.shade100,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  '+$rewardPoints điểm',
                  style: GoogleFonts.dongle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                    height: 1.0,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  child: Text(
                    'TUYỆT VỜI',
                    style: GoogleFonts.dongle(
                      fontSize: 26,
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

  Widget _buildRewardCard({
    required String id,
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required int currentValue,
    required int targetValue,
    required int rewardPoints,
    required bool isCompleted,
    required bool isClaimed,
    VoidCallback? onClaim,
  }) {
    final bool isClaimable = isCompleted && !isClaimed;
    final bool isBusy = _claimingIds.contains(id);
    final int shownCurrent =
        (isCompleted || isClaimed) ? targetValue : currentValue.clamp(0, targetValue);
    final double percent = targetValue > 0
        ? (shownCurrent / targetValue).clamp(0.0, 1.0)
        : 0.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: (isClaimable && !isBusy) ? onClaim : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isClaimable ? color.withValues(alpha: 0.06) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isClaimable
                  ? color
                  : (isClaimed
                      ? Colors.green.shade300
                      : Colors.grey.shade200),
              width: isClaimable ? 2.0 : 1.5,
            ),
            boxShadow: isClaimable
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.16),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    )
                  ],
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: (isCompleted || isClaimed)
                      ? color.withValues(alpha: 0.14)
                      : Colors.grey.shade100,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  (isCompleted || isClaimed) ? icon : Icons.lock_outline_rounded,
                  color: (isCompleted || isClaimed)
                      ? color
                      : Colors.grey.shade400,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.dongle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                        height: 1.0,
                      ),
                    ),
                    Text(
                      description,
                      style: GoogleFonts.dongle(
                        fontSize: 19,
                        color: Colors.grey.shade600,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 5),
                    LinearPercentIndicator(
                      padding: EdgeInsets.zero,
                      lineHeight: 9.0,
                      percent: percent,
                      backgroundColor: Colors.grey.shade200,
                      progressColor: isClaimed
                          ? Colors.green.shade400
                          : (isClaimable ? color : Colors.grey.shade400),
                      barRadius: const Radius.circular(5),
                      animation: false,
                      trailing: Padding(
                        padding: const EdgeInsets.only(left: 8.0),
                        child: Text(
                          '$shownCurrent/$targetValue',
                          style: GoogleFonts.dongle(
                            fontSize: 18,
                            color: Colors.grey.shade600,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isClaimed)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Text(
                    'Đã nhận',
                    style: GoogleFonts.dongle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade700,
                      height: 1.0,
                    ),
                  ),
                )
              else if (isClaimable)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      )
                    ],
                  ),
                  child: isBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Nhận',
                              style: GoogleFonts.dongle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                height: 0.9,
                              ),
                            ),
                            Text(
                              '+$rewardPoints',
                              style: GoogleFonts.dongle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.amber.shade100,
                                height: 0.95,
                              ),
                            ),
                          ],
                        ),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.stars_rounded,
                          color: Colors.amber.shade600, size: 18),
                      Text(
                        '+$rewardPoints',
                        style: GoogleFonts.dongle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade700,
                          height: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;
    if (user == null) return const Center(child: Text("Vui lòng đăng nhập"));
    _ensureTodayQuestStream(user.uid);

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _userStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Scaffold(backgroundColor: AppColors.background, body: Center(child: CircularProgressIndicator(color: AppColors.primary)));

        final data = snapshot.data!.data();
        if (data == null) return const SizedBox();

        final String name = data['name'] ?? "Người dùng";
        final String email = data['email'] ?? "Chưa có email";
        final String level = data['level'] ?? "Chưa chọn";
        final int totalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
        final int rawStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;
        final int streak = StreakService.evaluate(
          rawStreak: rawStreak,
          lastLearnDate: StreakService.parseTimestamp(data['lastLearnDate']),
        ).effectiveStreak;
        final List<dynamic> learnedList = (data['learnedUnits'] as List?) ?? [];
        final int learnedCount = learnedList.length;
        final Set<String> claimedAchievements =
            ((data['achievements'] as List?) ?? const [])
                .map((e) => e.toString())
                .toSet();

        final String? avatarUrl = data['avatarUrl'] as String?;
        final String? avatarBase64 = data['avatarBase64'] as String?;

        final String rankTitle = _getRankTitle(totalPoints);
        final List<dynamic> progressData = _getRankProgress(totalPoints);
        final int currentProgressPoints = progressData[0];
        final int targetPoints = progressData[1];
        final double percent = (progressData[2] as double).clamp(0.0, 1.0);
        final int remainingPoints = targetPoints - currentProgressPoints;
        final bool isMaxRank = percent >= 1.0 && totalPoints > 20000;

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SingleChildScrollView(
            child: Column(
              children: [
                // HEADER
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.only(top: 60, bottom: 50),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
                  ),
                  child: Column(
                    children: [
                      UserAvatar(
                        avatarUrl: avatarUrl,
                        avatarBase64: avatarBase64,
                        name: name,
                        radius: 55,
                        borderColor: Colors.white,
                        borderWidth: 4,
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.dongle(
                                  fontSize: 42,
                                  fontWeight: FontWeight.bold,
                                  height: 1.0,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => EditProfileScreen(currentName: name, currentAvatarUrl: avatarUrl, currentAvatarBase64: avatarBase64))),
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
                                child: const Icon(Icons.edit, color: Colors.white, size: 18),
                              ),
                            )
                          ],
                        ),
                      ),
                      Text(email, style: GoogleFonts.dongle(fontSize: 24, color: Colors.white.withValues(alpha: 0.9), height: 1.0)),

                      const SizedBox(height: 8),
                      // LEVEL BADGE (bấm để xem chi tiết khung CEFR & quy đổi chứng chỉ quốc tế)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: GestureDetector(
                          onTap: () => _showLevelInfoSheet(level),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    "Trình độ: ${CefrLevel.labelOf(level)}",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.dongle(
                                      fontSize: 22,
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      height: 1.0,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.info_outline_rounded,
                                    color: Colors.white, size: 17),
                              ],
                            ),
                          ),
                        ),
                      )
                    ],
                  ),
                ),

                // CONTENT
                Transform.translate(
                  offset: const Offset(0, -40),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // RANK CARD
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.amber.shade200, width: 2),
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 20, offset: const Offset(0, 10))]
                          ),
                          child: Column(
                            children: [
                              Text("Danh hiệu hiện tại", style: GoogleFonts.dongle(fontSize: 22, color: Colors.grey)),
                              Text(rankTitle, style: GoogleFonts.dongle(fontSize: 32, fontWeight: FontWeight.bold, color: AppColors.primary, height: 1.0), textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              LinearPercentIndicator(
                                lineHeight: 20.0,
                                percent: percent,
                                backgroundColor: Colors.grey.shade200,
                                progressColor: Colors.amber,
                                barRadius: const Radius.circular(10),
                                animation: true,
                                center: Text("${(percent * 100).toInt()}%", style: GoogleFonts.dongle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primary, height: 1.0)),
                              ),
                              const SizedBox(height: 12),
                              isMaxRank
                                  ? Text("Bạn đã đạt đẳng cấp tối thượng!", style: GoogleFonts.dongle(fontSize: 26, color: Colors.amber.shade700, fontWeight: FontWeight.bold), textAlign: TextAlign.center)
                                  : RichText(
                                textAlign: TextAlign.center,
                                text: TextSpan(
                                  style: GoogleFonts.dongle(fontSize: 24, color: Colors.grey.shade600, height: 1.0),
                                  children: [
                                    const TextSpan(text: "Cần thêm "),
                                    TextSpan(text: "$remainingPoints điểm", style: GoogleFonts.dongle(fontSize: 28, color: AppColors.primary, fontWeight: FontWeight.bold, height: 1.0)),
                                    const TextSpan(text: " nữa để thăng hạng"),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 24),

                        // STATS
                        Row(
                          children: [
                            _buildStatCard("Streak", "$streak 🔥", Colors.orange.shade50, Colors.orange),
                            const SizedBox(width: 16),
                            _buildStatCard("Tổng điểm", "$totalPoints 💎", Colors.blue.shade50, Colors.blue),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _buildStatCard("Đã học", "$learnedCount bài 📚", Colors.green.shade50, Colors.green),
                            const SizedBox(width: 16),
                            Expanded(child: Container()),
                          ],
                        ),

                        const SizedBox(height: 30),

                        // DAILY QUESTS (NHIỆM VỤ HẰNG NGÀY)
                        StreamBuilder<DailyQuestProgressSnapshot>(
                          stream: _dailyQuestStream,
                          builder: (context, questSnap) {
                            final daily = questSnap.data ??
                                DailyQuestProgressSnapshot(
                                    dateKey: _dailyQuestDateKey);
                            final doneCount = DailyQuestService.allDailyQuests
                                .where((q) =>
                                    DailyQuestService.isCompleted(q, daily))
                                .length;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Nhiệm vụ hằng ngày',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.dongle(
                                          fontSize: 32,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.black87,
                                          height: 1.0,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.shade50,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        '$doneCount/${DailyQuestService.allDailyQuests.length} hoàn thành',
                                        style: GoogleFonts.dongle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.primary,
                                          height: 1.0,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount:
                                      DailyQuestService.allDailyQuests.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final quest =
                                        DailyQuestService.allDailyQuests[index];
                                    final currentVal =
                                        DailyQuestService.progressOf(
                                            quest.id, daily);
                                    final isCompleted =
                                        DailyQuestService.isCompleted(
                                            quest, daily);
                                    final isClaimed =
                                        DailyQuestService.isClaimed(
                                            quest, daily);

                                    return _buildRewardCard(
                                      id: quest.id,
                                      title: quest.title,
                                      description: quest.description,
                                      icon: quest.icon,
                                      color: quest.color,
                                      currentValue: currentVal,
                                      targetValue: quest.targetCount,
                                      rewardPoints: quest.rewardPoints,
                                      isCompleted: isCompleted,
                                      isClaimed: isClaimed,
                                      onClaim: () =>
                                          _handleClaimDailyQuest(quest),
                                    );
                                  },
                                ),
                              ],
                            );
                          },
                        ),

                        const SizedBox(height: 28),

                        // ACHIEVEMENTS (THÀNH TỰU DÀI HẠN)
                        Text(
                          'Thành tựu',
                          style: GoogleFonts.dongle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 10),

                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _achievementService.allAchievements.length,
                          separatorBuilder: (ctx, index) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item =
                                _achievementService.allAchievements[index];
                            final currentVal = _achievementService
                                .currentValueFor(
                              item.id,
                              streak: streak,
                              totalPoints: totalPoints,
                              learnedCount: learnedCount,
                            );
                            final isClaimed =
                                claimedAchievements.contains(item.id);
                            final isCompleted = isClaimed ||
                                _achievementService.isMet(
                                  item,
                                  streak: streak,
                                  totalPoints: totalPoints,
                                  learnedCount: learnedCount,
                                );

                            return _buildRewardCard(
                              id: item.id,
                              title: item.title,
                              description: item.description,
                              icon: item.icon,
                              color: item.color,
                              currentValue: currentVal,
                              targetValue: item.targetValue,
                              rewardPoints: item.rewardPoints,
                              isCompleted: isCompleted,
                              isClaimed: isClaimed,
                              onClaim: () => _handleClaimAchievement(item),
                            );
                          },
                        ),

                        const SizedBox(height: 30),

                        // SETTINGS
                        Text("Cài Đặt Ứng Dụng", style: GoogleFonts.dongle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.black87, height: 1.0)),
                        const SizedBox(height: 12),

                        // [ĐÃ SỬA GIAO DIỆN] Thêm viền (border) rõ hơn
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            // Thêm viền màu xám đậm và dày hơn một chút
                            border: Border.all(color: Colors.grey.shade300, width: 2.0),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
                          ),
                          child: Column(
                            children: [
                              // SOUND SWITCH
                              SwitchListTile(
                                title: Text("Hiệu ứng âm thanh", style: GoogleFonts.dongle(fontSize: 26, height: 1.0)),
                                subtitle: Text("Bật tiếng khi làm bài", style: GoogleFonts.dongle(fontSize: 20, color: Colors.grey, height: 1.0)),
                                secondary: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(color: Colors.blue.shade50, shape: BoxShape.circle),
                                  child: Icon(Icons.volume_up_rounded, color: Colors.blue.shade400),
                                ),
                                value: _isSoundEnabled,
                                activeThumbColor: AppColors.primary,
                                onChanged: _toggleSound,
                              ),
                              Divider(height: 1, color: Colors.grey.shade100),

                              // REMINDER TOGGLE + TIME PICKER
                              SwitchListTile(
                                title: Text("Nhắc nhở học tập", style: GoogleFonts.dongle(fontSize: 26, height: 1.0)),
                                subtitle: Text(
                                  _isReminderEnabled
                                      ? "Hằng ngày vào lúc ${_formatTime(_reminderTime)}"
                                      : "Đang tắt thông báo nhắc học",
                                  style: GoogleFonts.dongle(
                                    fontSize: 20,
                                    color: _isReminderEnabled ? AppColors.primary : Colors.grey,
                                    height: 1.0,
                                  ),
                                ),
                                secondary: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(color: Colors.orange.shade50, shape: BoxShape.circle),
                                  child: Icon(Icons.alarm_rounded, color: Colors.orange.shade400),
                                ),
                                value: _isReminderEnabled,
                                activeThumbColor: AppColors.primary,
                                onChanged: _toggleReminder,
                              ),
                              if (_isReminderEnabled) ...[
                                Divider(height: 1, color: Colors.grey.shade100),
                                ListTile(
                                  onTap: _showModernTimePicker,
                                  title: Text("Giờ nhắc học", style: GoogleFonts.dongle(fontSize: 24, color: Colors.grey.shade700, height: 1.0)),
                                  leading: const SizedBox(width: 40),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                                      child: Text(_formatTime(_reminderTime), style: GoogleFonts.dongle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87, height: 1.0)),
                                    ),
                                  ),
                                ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 40),

                        // LOGOUT
                        GestureDetector(
                          onTap: () async {
                            final nav = Navigator.of(context);
                            try {
                              await NotificationService().cancelAll();
                            } catch (_) {}
                            await AuthService().logout();
                            if (mounted) {
                              nav.pushAndRemoveUntil(
                                MaterialPageRoute(
                                    builder: (_) => const LoginScreen()),
                                (route) => false,
                              );
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.red.shade100, width: 1.5),
                                boxShadow: [BoxShadow(color: Colors.red.withValues(alpha: 0.1), blurRadius: 10, offset: const Offset(0, 4))]
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                                  child: const Icon(Icons.logout, color: Colors.red),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    "Đăng xuất tài khoản",
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.dongle(fontSize: 28, height: 1.0, fontWeight: FontWeight.bold, color: Colors.red.shade400),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(Icons.arrow_forward_ios, size: 18, color: Colors.red.shade200),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 30),
                        // Thêm SizedBox để tránh bị nút Chatbot che
                        const SizedBox(height: 60),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatCard(String title, String value, Color bgColor, Color textColor) {
    return Expanded(
      child: Container(
        constraints: const BoxConstraints(minHeight: 100),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: textColor.withValues(alpha: 0.2), width: 1.5),
            boxShadow: [BoxShadow(color: textColor.withValues(alpha: 0.1), blurRadius: 8, offset: const Offset(0, 4))]
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(value, style: GoogleFonts.dongle(fontSize: 28, fontWeight: FontWeight.bold, color: textColor, height: 1.0)),
            Text(title, style: GoogleFonts.dongle(fontSize: 22, color: textColor.withValues(alpha: 0.8), height: 1.0)),
          ],
        ),
      ),
    );
  }
}