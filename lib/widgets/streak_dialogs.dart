import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/core/services/streak_service.dart';

/// Shows an encouraging Duolingo-style alert when the learner returns after
/// missing at least 1 full calendar day and their streak has been reset to 0.
Future<void> showStreakBrokenDialog(
  BuildContext context, {
  required int previousStreak,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogCtx) => Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.orange.shade300, width: 3),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.local_fire_department_rounded,
                  size: 50,
                  color: Colors.grey.shade500,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Chuỗi $previousStreak ngày đã kết thúc!',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: Colors.orange.shade900,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Bạn đã bỏ lỡ hôm qua nên chuỗi đã quay về 0. Hoàn thành 1 bài học hôm nay để bắt đầu lại từ ngày 1 nhé!',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 22,
                  color: Colors.grey.shade700,
                  height: 1.12,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.streak,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'BẮT ĐẦU LẠI NGAY',
                      style: GoogleFonts.dongle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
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

/// Shows current daily streak status when the learner taps the flame pill on HomeScreen.
Future<void> showStreakStatusDialog(
  BuildContext context, {
  required StreakSnapshot snapshot,
}) {
  final int hoursLeft = snapshot.remainingBeforeMidnight.inHours;
  final int minsLeft = snapshot.remainingBeforeMidnight.inMinutes.remainder(60);
  final String countdown = hoursLeft > 0
      ? '${hoursLeft}g ${minsLeft}p'
      : '${minsLeft.clamp(1, 59)} phút';

  final Color accent;
  final Color badgeBg;
  final Color badgeFg;
  final String badgeText;
  final String description;

  switch (snapshot.visualState) {
    case StreakVisualState.activeToday:
      accent = AppColors.streak;
      badgeBg = Colors.green.shade50;
      badgeFg = Colors.green.shade800;
      badgeText = 'Đã giữ chuỗi hôm nay ✓';
      description =
          'Tuyệt vời! Bạn đã hoàn thành mục tiêu học hôm nay. Quay lại sau 00:00 ngày mai để nối lên ${snapshot.effectiveStreak + 1} ngày nhé!';
    case StreakVisualState.pendingToday:
      accent = Colors.orange.shade700;
      badgeBg = Colors.orange.shade50;
      badgeFg = Colors.orange.shade900;
      badgeText = 'Hôm nay chưa học • Còn $countdown';
      description =
          'Hãy hoàn thành 1 bài Từ vựng, Kiểm tra hoặc Ôn câu sai trước 00:00 đêm nay để nối chuỗi lên ${snapshot.effectiveStreak + 1} ngày!';
    case StreakVisualState.inactive:
      accent = Colors.grey.shade600;
      badgeBg = Colors.grey.shade100;
      badgeFg = Colors.grey.shade700;
      badgeText = 'Chưa có chuỗi hôm nay';
      description =
          'Hoàn thành 1 bài học bất kỳ hôm nay (Từ vựng, Kiểm tra hoặc Ôn câu sai) để bắt đầu chuỗi ngày 1!';
  }

  return showDialog<void>(
    context: context,
    builder: (dialogCtx) => Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: accent.withValues(alpha: 0.45), width: 2.5),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                size: 68,
                color: accent,
              ),
              const SizedBox(height: 6),
              Text(
                'Chuỗi ${snapshot.effectiveStreak} ngày',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 38,
                  fontWeight: FontWeight.bold,
                  color: accent,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  badgeText,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: badgeFg,
                    height: 1.05,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                description,
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 22,
                  color: Colors.grey.shade700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Mỗi ngày học tính từ 00:00 đến 23:59. Bỏ lỡ trọn 1 ngày chuỗi sẽ quay về 0.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(
                    fontSize: 20,
                    color: Colors.blue.shade900,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text(
                    'ĐÃ HIỂU',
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
    ),
  );
}
