import '../../../core/models/cefr_level.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/widgets/app_button.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import '../../home/screens/home_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  String? _selectedCode;
  bool _isLoading = false;

  Future<void> _saveAndGoHome() async {
    if (_selectedCode == null || _isLoading) return;
    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final levelCode = CefrLevel.require(_selectedCode);
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({'level': levelCode}, SetOptions(merge: true));
        await AuthService().syncCurrentUserToBackend();

        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const HomeScreen()),
            (route) => false,
          );
          return;
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không lưu được trình độ. Vui lòng thử lại.'),
          ),
        );
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        // 1. Tiêu đề dùng Font Dongle
        title: Text(
          "Chọn trình độ",
          style: GoogleFonts.dongle(
            fontSize: 40,
            color: AppColors.textMain,
            fontWeight: FontWeight.bold,
          ),
        ),
        automaticallyImplyLeading:
            false, // Ẩn nút back vì đây là màn hình bắt buộc
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 10),
        child: Column(
          children: [
            // 2. Mô tả dùng Font Dongle
            Text(
              "Để HisuESL gợi ý bài học phù hợp nhất cho bạn nhé!",
              textAlign: TextAlign.center,
              style: GoogleFonts.dongle(
                  fontSize: 28, color: AppColors.textLight, height: 1.1),
            ),
            const SizedBox(height: 30),

            // Danh sách các lựa chọn 3D kèm mô tả năng lực CEFR
            Expanded(
              child: ListView.builder(
                itemCount: CefrLevel.codes.length,
                itemBuilder: (ctx, index) {
                  return _build3DOption(CefrLevel.codes[index]);
                },
              ),
            ),

            const SizedBox(height: 16),

            // Nút hoàn thành 3D (Dùng AppButton với disabled/primary variants)
            _isLoading
                ? const CircularProgressIndicator(color: AppColors.primary)
                : (_selectedCode == null
                    ? AppButton.disabled(text: "HOÀN THÀNH")
                    : AppButton.primary(
                        text: "HOÀN THÀNH", onPressed: _saveAndGoHome)),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  // --- WIDGET CON: Nút lựa chọn 3D kèm mô tả CEFR ---
  Widget _build3DOption(String code) {
    final isSelected = _selectedCode == code;
    final title = CefrLevel.labels[code] ?? code;
    final description = CefrLevel.descriptions[code] ?? '';

    final bgColor = isSelected ? AppColors.primary : Colors.white;
    final textColor = isSelected ? Colors.white : AppColors.textMain;
    final descColor = isSelected
        ? Colors.white.withValues(alpha: 0.9)
        : Colors.grey.shade600;
    final shadowColor =
        isSelected ? AppColors.primaryShadow : Colors.grey.shade200;
    final double shadowOffset = isSelected ? 2.0 : 6.0;

    return GestureDetector(
      onTap: () => setState(() => _selectedCode = code),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color:
                isSelected ? AppColors.primaryShadow : Colors.grey.shade300,
            width: isSelected ? 0 : 2,
          ),
          boxShadow: [
            BoxShadow(
              color: shadowColor,
              offset: Offset(0, shadowOffset),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.22)
                    : AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                code,
                style: GoogleFonts.dongle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : AppColors.primary,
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
                    title,
                    style: GoogleFonts.dongle(
                      fontSize: 30,
                      color: textColor,
                      fontWeight: FontWeight.bold,
                      height: 1.0,
                    ),
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: GoogleFonts.dongle(
                        fontSize: 21,
                        color: descColor,
                        height: 1.05,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (isSelected)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child:
                    const Icon(Icons.check, color: AppColors.primary, size: 20),
              )
            else
              Icon(
                Icons.circle_outlined,
                color: Colors.grey.shade300,
                size: 28,
              ),
          ],
        ),
      ),
    );
  }
}
