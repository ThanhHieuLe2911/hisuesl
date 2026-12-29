import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/features/auth/screens/onboarding_screen.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/auth/widgets/registration_step_header.dart';
import 'package:hisuesl/widgets/common_button.dart';
import 'package:hisuesl/widgets/custom_snackbar.dart';
import 'package:hisuesl/widgets/custom_textfield.dart';

/// Bước 3/3: Sau khi email đã khớp OTP, học viên nhập tên hiển thị và mật khẩu.
class CompleteRegistrationScreen extends StatefulWidget {
  final String verifiedEmail;
  final AuthService? authService;

  const CompleteRegistrationScreen({
    super.key,
    required this.verifiedEmail,
    this.authService,
  });

  @override
  State<CompleteRegistrationScreen> createState() =>
      _CompleteRegistrationScreenState();
}

class _CompleteRegistrationScreenState
    extends State<CompleteRegistrationScreen> {
  final _nameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleComplete() async {
    FocusScope.of(context).unfocus();

    final name = _nameCtrl.text.trim();
    final pass = _passCtrl.text;

    if (name.isEmpty) {
      CustomSnackBar.error(context, 'Vui lòng nhập tên hiển thị.');
      return;
    }
    if (pass.length < 6) {
      CustomSnackBar.error(context, 'Mật khẩu phải từ 6 ký tự trở lên.');
      return;
    }
    if (pass != _confirmPassCtrl.text) {
      CustomSnackBar.error(context, 'Mật khẩu nhập lại không khớp.');
      return;
    }

    setState(() => _isLoading = true);
    final authService = widget.authService ?? AuthService();
    final result = await authService.registerDetailed(
      widget.verifiedEmail,
      pass,
      name,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result.user != null) {
      CustomSnackBar.success(context, 'Đăng ký tài khoản thành công!');
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const OnboardingScreen()),
        (route) => false,
      );
    } else {
      CustomSnackBar.error(
        context,
        result.error ?? 'Đăng ký thất bại. Vui lòng thử lại.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: AppColors.textMain),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            children: [
              const RegistrationStepHeader(
                currentStep: 3,
                icon: Icons.person_add_alt_1_rounded,
                title: 'Hoàn tất tài khoản',
                subtitle: 'Đặt tên hiển thị và mật khẩu đăng nhập',
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.green.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.verified_rounded,
                        size: 18, color: Colors.green.shade700),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        widget.verifiedEmail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dongle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.green.shade800,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              CustomTextField(
                label: 'Tên hiển thị',
                controller: _nameCtrl,
                icon: Icons.person_rounded,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              CustomTextField(
                label: 'Mật khẩu',
                controller: _passCtrl,
                icon: Icons.lock_rounded,
                obscureText: true,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              CustomTextField(
                label: 'Nhập lại mật khẩu',
                controller: _confirmPassCtrl,
                icon: Icons.lock_outline_rounded,
                obscureText: true,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 24),
              _isLoading
                  ? const CircularProgressIndicator(color: AppColors.primary)
                  : CommonButton(
                      text: 'HOÀN TẤT ĐĂNG KÝ',
                      onPressed: _handleComplete,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
