import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';

/// Thanh tiến trình 3 bước đồng bộ cho quy trình đăng ký:
/// Bước 1: Nhập Email -> Bước 2: Xác thực OTP -> Bước 3: Tên & Mật khẩu.
class RegistrationStepHeader extends StatelessWidget {
  final int currentStep; // 1, 2, or 3
  final IconData icon;
  final String title;
  final String subtitle;

  const RegistrationStepHeader({
    super.key,
    required this.currentStep,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  static const List<String> _labels = ['Email', 'Mã OTP', 'Tài khoản'];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Stepper pill bar (circle on top + short label below — overflow-proof on narrow screens)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.grey.shade200, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int i = 0; i < 3; i++) ...[
                Expanded(
                  child: _buildStepChip(stepNumber: i + 1, label: _labels[i]),
                ),
                if (i < 2)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 13),
                      child: Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: (i + 1) < currentStep
                              ? Colors.green.shade400
                              : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Circular icon badge matching LoginScreen visual language
        Container(
          height: 74,
          width: 74,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.25),
              width: 2,
            ),
          ),
          child: Icon(icon, size: 36, color: AppColors.primary),
        ),
        const SizedBox(height: 10),

        Text(
          title,
          style: GoogleFonts.dongle(
            fontSize: 40,
            fontWeight: FontWeight.bold,
            color: AppColors.textMain,
            height: 1.0,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: GoogleFonts.dongle(
            fontSize: 22,
            color: AppColors.textLight,
            height: 1.05,
          ),
        ),
      ],
    );
  }

  Widget _buildStepChip({required int stepNumber, required String label}) {
    final bool isDone = stepNumber < currentStep;
    final bool isActive = stepNumber == currentStep;

    final Color circleBg = isDone
        ? Colors.green.shade500
        : (isActive ? AppColors.primary : Colors.grey.shade200);
    final Color circleFg = (isDone || isActive)
        ? Colors.white
        : Colors.grey.shade500;
    final Color textColor = isActive
        ? AppColors.primary
        : (isDone ? Colors.green.shade700 : Colors.grey.shade500);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: circleBg,
            shape: BoxShape.circle,
          ),
          child: isDone
              ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
              : Text(
                  '$stepNumber',
                  style: GoogleFonts.dongle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: circleFg,
                    height: 1.0,
                  ),
                ),
        ),
        const SizedBox(height: 5),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: GoogleFonts.dongle(
              fontSize: 21,
              fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
              color: textColor,
              height: 1.0,
            ),
          ),
        ),
      ],
    );
  }
}
