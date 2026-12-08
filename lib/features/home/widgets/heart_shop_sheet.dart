import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/learn/services/quiz_service.dart';
import 'package:hisuesl/widgets/app_bottom_sheet.dart';

class HeartShopSheet extends StatefulWidget {
  final int currentPoints;
  final int? currentHearts;

  const HeartShopSheet({
    super.key,
    required this.currentPoints,
    this.currentHearts,
  });

  @override
  State<HeartShopSheet> createState() => _HeartShopSheetState();
}

class _HeartShopSheetState extends State<HeartShopSheet> {
  bool _isPurchasing = false;

  @override
  Widget build(BuildContext context) {
    final int? hearts = widget.currentHearts;
    final int missingHearts = hearts == null ? 5 : (5 - hearts).clamp(0, 5);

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
              if (hearts != null && hearts >= 5) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      "Tim đã đầy (5/5), chưa cần mua thêm!",
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dongle(
                        fontSize: 22,
                        color: Colors.green.shade800,
                        height: 1.05,
                      ),
                    ),
                  ),
                ),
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
          const SizedBox(width: 16),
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
                    "Chỉ thiếu $missingHearts tim — chọn gói nhỏ hơn",
                    style: GoogleFonts.dongle(
                      fontSize: 19,
                      color: Colors.orange.shade700,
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