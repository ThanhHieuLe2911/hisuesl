import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/features/auth/screens/otp_screen.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/auth/services/otp_service.dart';
import 'package:hisuesl/features/auth/widgets/registration_step_header.dart';
import 'package:hisuesl/widgets/common_button.dart';
import 'package:hisuesl/widgets/custom_snackbar.dart';
import 'package:hisuesl/widgets/custom_textfield.dart';
import 'login_screen.dart';

/// Bước 1/3: Nhập địa chỉ Email để nhận mã xác thực OTP 6 chữ số.
class RegisterScreen extends StatefulWidget {
  final Future<OtpResult> Function(String email)? sendOtpFn;
  final Future<OtpResult> Function(String email, String code)? verifyOtpFn;
  final AuthService? authService;

  const RegisterScreen({
    super.key,
    this.sendOtpFn,
    this.verifyOtpFn,
    this.authService,
  });

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _emailCtrl = TextEditingController();
  bool _isLoading = false;

  static final RegExp _emailRegex =
      RegExp(r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$');

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSendOtp() async {
    FocusScope.of(context).unfocus();
    final email = _emailCtrl.text.trim().toLowerCase();

    if (email.isEmpty || !_emailRegex.hasMatch(email)) {
      CustomSnackBar.error(context, 'Vui lòng nhập địa chỉ email hợp lệ.');
      return;
    }

    setState(() => _isLoading = true);
    final sender = widget.sendOtpFn ?? OtpService.sendOtp;
    final result = await sender(email);
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result.success) {
      CustomSnackBar.success(
        context,
        'Đã gửi mã OTP! Kiểm tra Gmail hoặc mục thư rác.',
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OtpScreen(
            email: email,
            initialCooldown: result.resendCooldown,
            sendOtpFn: widget.sendOtpFn,
            verifyOtpFn: widget.verifyOtpFn,
            authService: widget.authService,
          ),
        ),
      );
    } else {
      CustomSnackBar.error(context, result.message);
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
                currentStep: 1,
                icon: Icons.mark_email_unread_rounded,
                title: 'Tạo tài khoản mới',
                subtitle: 'Nhập email để nhận mã xác thực 6 số',
              ),
              const SizedBox(height: 24),
              CustomTextField(
                label: 'Email',
                controller: _emailCtrl,
                icon: Icons.email_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 26),
              _isLoading
                  ? const CircularProgressIndicator(color: AppColors.primary)
                  : CommonButton(
                      text: 'TIẾP TỤC',
                      onPressed: _handleSendOtp,
                    ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Đã có tài khoản? ',
                    style: GoogleFonts.dongle(
                      fontSize: 24,
                      color: AppColors.textLight,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    ),
                    child: Text(
                      'Đăng nhập',
                      style: GoogleFonts.dongle(
                        fontSize: 24,
                        color: AppColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
