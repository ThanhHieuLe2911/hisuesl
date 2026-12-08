import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/auth/services/otp_service.dart';
import 'package:hisuesl/widgets/common_button.dart';
import 'package:hisuesl/widgets/custom_textfield.dart';
import 'package:hisuesl/widgets/custom_snackbar.dart';
import 'onboarding_screen.dart';

class OtpScreen extends StatefulWidget {
  final String email;
  final String password;
  final String name;
  final int initialCooldown;

  const OtpScreen({
    super.key,
    required this.email,
    required this.password,
    required this.name,
    this.initialCooldown = 60,
  });

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _otpCtrl = TextEditingController();
  bool _isLoading = false;
  bool _isResending = false;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _startCooldown(widget.initialCooldown);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otpCtrl.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = seconds);
    if (seconds <= 0) return;
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _handleResendOtp() async {
    if (_cooldownSeconds > 0 || _isResending) return;
    setState(() => _isResending = true);
    final res = await OtpService.sendOtp(widget.email);
    if (!mounted) return;
    setState(() => _isResending = false);

    if (res.success) {
      CustomSnackBar.success(context, 'Đã gửi lại mã OTP mới đến email của bạn!');
      _startCooldown(res.resendCooldown);
    } else {
      CustomSnackBar.error(context, res.message);
    }
  }

  Future<void> _verifyAndRegister() async {
    FocusScope.of(context).unfocus();
    final code = _otpCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      CustomSnackBar.error(context, "Vui lòng nhập đủ 6 chữ số OTP!");
      return;
    }

    setState(() => _isLoading = true);

    final otpCheck = await OtpService.verifyOtp(widget.email, code);
    if (!mounted) return;
    if (!otpCheck.success) {
      setState(() => _isLoading = false);
      CustomSnackBar.error(context, otpCheck.message);
      return;
    }

    final user = await AuthService().register(
      widget.email,
      widget.password,
      widget.name,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (user != null) {
      CustomSnackBar.success(context, "Đăng ký tài khoản thành công!");
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const OnboardingScreen()),
        (route) => false,
      );
    } else {
      CustomSnackBar.error(
          context, "Đăng ký thất bại (Email đã tồn tại hoặc lỗi mạng)");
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24.0),
        child: Column(
          children: [
            const SizedBox(height: 20),
            Text(
              "Xác thực Email",
              style: GoogleFonts.dongle(
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMain,
                  height: 1.0),
              textAlign: TextAlign.center,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10.0),
              child: Text(
                "Nhập mã 6 số đã được gửi đến:\n${widget.email}\n(Mã có hiệu lực trong 5 phút)",
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                    fontSize: 24, color: AppColors.textLight, height: 1.1),
              ),
            ),
            const SizedBox(height: 36),
            CustomTextField(
              label: "Mã OTP (6 số)",
              controller: _otpCtrl,
              icon: Icons.security_rounded,
            ),
            const SizedBox(height: 32),
            _isLoading
                ? const CircularProgressIndicator(color: AppColors.primary)
                : CommonButton(text: "XÁC NHẬN", onPressed: _verifyAndRegister),
            const SizedBox(height: 20),
            TextButton(
              onPressed: (_cooldownSeconds > 0 || _isResending)
                  ? null
                  : _handleResendOtp,
              child: Text(
                _isResending
                    ? "Đang gửi lại mã..."
                    : (_cooldownSeconds > 0
                        ? "Gửi lại mã sau ${_cooldownSeconds}s"
                        : "Không nhận được mã? Gửi lại OTP"),
                style: GoogleFonts.dongle(
                  fontSize: 24,
                  color: _cooldownSeconds > 0
                      ? Colors.grey
                      : AppColors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
