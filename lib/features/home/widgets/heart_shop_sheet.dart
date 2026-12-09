import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/learn/services/quiz_service.dart';
import 'package:hisuesl/features/srs/screens/srs_review_screen.dart';
import 'package:hisuesl/widgets/app_bottom_sheet.dart';

class HeartShopSheet extends StatefulWidget {
  static const int minPackCost = 1000;

  final int currentPoints;
  final int? currentHearts;
  final Timestamp? lastHeartUpdate;

  const HeartShopSheet({
    super.key,
    required this.currentPoints,
    this.currentHearts,
    this.lastHeartUpdate,
  });

  @override
  State<HeartShopSheet> createState() => _HeartShopSheetState();
}

class _HeartShopSheetState extends State<HeartShopSheet> {
  bool _isPurchasing = false;
  Timer? _countdownTimer;
  String _countdownText = '';

  @override
  void initState() {
    super.initState();
    _startCountdownIfNeeded();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startCountdownIfNeeded() {
    final hearts = widget.currentHearts;
    final lastUpdate = widget.lastHeartUpdate;
    if (hearts == null || hearts >= 5 || lastUpdate == null) return;

    void tick() {
      final diff = lastUpdate
          .toDate()
          .add(const Duration(minutes: 10))
          .difference(DateTime.now());
      final nextText = diff.isNegative
          ? '00:00'
          : '${diff.inMinutes.remainder(60).toString().padLeft(2, '0')}:${diff.inSeconds.remainder(60).toString().padLeft(2, '0')}';
      if (mounted && nextText != _countdownText) {
        setState(() => _countdownText = nextText);
      }
      if (diff.isNegative) {
        _countdownTimer?.cancel();
      }
    }

    tick();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  Widget? _buildStatusBanner(int? hearts, int missingHearts) {
    // Đầy 5/5 tim: không cần banner thông báo thừa
    if (hearts == null || hearts >= 5) return null;

    final bool canAffordMin = widget.currentPoints >= HeartShopSheet.minPackCost;
    final int pointsShort =
        (HeartShopSheet.minPackCost - widget.currentPoints).clamp(0, 1000000);
    final String regenHint = _countdownText.isNotEmpty
        ? 'Hồi 1 tim sau $_countdownText'
        : 'Tự hồi 1 tim sau 10 phút';

    if (hearts == 0 && !canAffordMin) {
      return Column(
        children: [
          _statusCard(
            bg: Colors.orange.shade50,
            border: Colors.orange.shade200,
            icon: Icons.hourglass_bottom_rounded,
            iconColor: Colors.orange.shade700,
            title: 'Thiếu $pointsShort điểm để đổi tim',
            titleColor: Colors.orange.shade900,
            subtitle: '$regenHint • Hoặc ôn câu sai nhận tim ngay!',
            subtitleColor: Colors.orange.shade800,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.psychology_alt_rounded,
                  color: Colors.white, size: 20),
              onPressed: () async {
                final recovered = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SrsReviewScreen(
                      includeUpcoming: true,
                      forHeartRecovery: true,
                    ),
                  ),
                );
                if (recovered == true && mounted) {
                  Navigator.pop(context, true);
                }
              },
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'ÔN CÂU SAI NHẬN +1 TIM MIỄN PHÍ',
                  maxLines: 1,
                  style: GoogleFonts.dongle(
                    fontSize: 23,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    height: 1.0,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (hearts == 0 && canAffordMin) {
      return _statusCard(
        bg: Colors.blue.shade50,
        border: Colors.blue.shade200,
        icon: Icons.bolt_rounded,
        iconColor: Colors.blue.shade700,
        title: 'Hết tim! Chọn gói bên dưới để đổi ngay',
        titleColor: Colors.blue.shade900,
        subtitle: '$regenHint nếu bạn muốn chờ miễn phí',
        subtitleColor: Colors.blue.shade700,
      );
    }

    if (!canAffordMin) {
      return _statusCard(
        bg: Colors.orange.shade50,
        border: Colors.orange.shade200,
        icon: Icons.info_outline_rounded,
        iconColor: Colors.orange.shade700,
        title: 'Thiếu $pointsShort điểm để đổi 1 tim',
        titleColor: Colors.orange.shade900,
        subtitle: 'Còn $hearts tim để học • $regenHint',
        subtitleColor: Colors.orange.shade800,
      );
    }

    return _statusCard(
      bg: Colors.blue.shade50,
      border: Colors.blue.shade200,
      icon: Icons.favorite_outline_rounded,
      iconColor: Colors.blue.shade700,
      title: 'Đang thiếu $missingHearts tim • Chọn gói phù hợp',
      titleColor: Colors.blue.shade900,
      subtitle: regenHint,
      subtitleColor: Colors.blue.shade700,
    );
  }

  Widget _statusCard({
    required Color bg,
    required Color border,
    required IconData icon,
    required Color iconColor,
    required String title,
    required Color titleColor,
    required String subtitle,
    required Color subtitleColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.dongle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.dongle(
                    fontSize: 19,
                    color: subtitleColor,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int? hearts = widget.currentHearts;
    final int missingHearts = hearts == null ? 5 : (5 - hearts).clamp(0, 5);
    final Widget? banner = _buildStatusBanner(hearts, missingHearts);

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppBottomSheet.handleBar(),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      "Cửa hàng Tim",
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
                  if (hearts != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.favorite_rounded,
                              color: Colors.red, size: 18),
                          const SizedBox(width: 4),
                          Text(
                            "$hearts/5",
                            style: GoogleFonts.dongle(
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade700,
                              height: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.emoji_events_rounded,
                            color: Colors.amber, size: 20),
                        const SizedBox(width: 4),
                        Text(
                          "${widget.currentPoints}",
                          style: GoogleFonts.dongle(
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                            color: Colors.amber.shade900,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (banner != null) ...[
                const SizedBox(height: 12),
                banner,
              ],
              const SizedBox(height: 16),
              _buildShopItem(
                context,
                hearts: 1,
                cost: 1000,
                color: Colors.blue,
                missingHearts: missingHearts,
              ),
              _buildShopItem(
                context,
                hearts: 3,
                cost: 2500,
                color: Colors.purple,
                missingHearts: missingHearts,
              ),
              _buildShopItem(
                context,
                hearts: 5,
                cost: 4000,
                color: Colors.pink,
                isBestValue: true,
                missingHearts: missingHearts,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShopItem(
    BuildContext context, {
    required int hearts,
    required int cost,
    required Color color,
    required int missingHearts,
    bool isBestValue = false,
  }) {
    final bool isFull = missingHearts == 0;
    final bool exceedsCap = !isFull && hearts > missingHearts;
    final bool hasEnoughPoints = widget.currentPoints >= cost;
    final bool canBuy = !isFull && !exceedsCap && hasEnoughPoints && !_isPurchasing;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: (isFull || exceedsCap) ? Colors.grey.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.shade100,
            offset: const Offset(0, 4),
            blurRadius: 10,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (isFull || exceedsCap ? Colors.grey : color)
                  .withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.favorite_rounded,
              color: (isFull || exceedsCap) ? Colors.grey : color,
              size: 30,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Hồi $hearts Tim",
                  style: GoogleFonts.dongle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: (isFull || exceedsCap)
                        ? Colors.grey.shade500
                        : Colors.black87,
                    height: 1.0,
                  ),
                ),
                if (exceedsCap)
                  Text(
                    "Chỉ thiếu $missingHearts tim",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dongle(
                      fontSize: 19,
                      color: Colors.orange.shade700,
                      height: 1.0,
                    ),
                  )
                else if (!isFull && !hasEnoughPoints)
                  Text(
                    "Thiếu ${cost - widget.currentPoints} điểm",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dongle(
                      fontSize: 19,
                      color: Colors.grey.shade600,
                      height: 1.0,
                    ),
                  )
                else if (isBestValue)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      "TIẾT KIỆM NHẤT",
                      style: GoogleFonts.dongle(
                        fontSize: 16,
                        color: Colors.white,
                        height: 1.0,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: canBuy ? color : Colors.grey.shade300,
              disabledBackgroundColor: Colors.grey.shade300,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            onPressed: canBuy ? () => _handleBuy(cost, hearts) : null,
            child: Row(
              children: [
                const Icon(Icons.emoji_events_rounded,
                    size: 18, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  "$cost",
                  style: GoogleFonts.dongle(
                    fontSize: 24,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleBuy(int cost, int amount) async {
    if (_isPurchasing) return;
    setState(() => _isPurchasing = true);

    final result = await QuizService().buyHearts(cost, amount);
    if (!mounted) return;
    setState(() => _isPurchasing = false);

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (result == "success") {
      Navigator.pop(context, true);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            "Thành công! Bạn đã nhận được +$amount tim ❤️",
            style: GoogleFonts.dongle(fontSize: 24, color: Colors.white),
          ),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            result,
            style: GoogleFonts.dongle(fontSize: 24, color: Colors.white),
          ),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}