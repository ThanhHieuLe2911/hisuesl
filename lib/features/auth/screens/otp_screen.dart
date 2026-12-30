import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/features/auth/screens/complete_registration_screen.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/auth/services/otp_service.dart';
import 'package:hisuesl/features/auth/widgets/registration_step_header.dart';
import 'package:hisuesl/widgets/common_button.dart';
import 'package:hisuesl/widgets/custom_snackbar.dart';
import 'package:hisuesl/widgets/custom_textfield.dart';

/// Bước 2/3: Xác thực mã OTP 6 chữ số đã gửi về email trước khi thiết lập tên & mật khẩu.
class OtpScreen extends StatefulWidget {
  final String email;
  final int initialCooldown;
  final Future<OtpResult> Function(String email)? sendOtpFn;
  final Future<OtpResult> Function(String email, String code)? verifyOtpFn;
  final AuthService? authService;

  const OtpScreen({
    super.key,
    required this.email,
    this.initialCooldown = 60,
    this.sendOtpFn,
    this.verifyOtpFn,
    this.authService,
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
    final sender = widget.sendOtpFn ?? OtpService.sendOtp;
    final res = await sender(widget.email);
    if (!mounted) return;
    setState(() => _isResending = false);

    if (res.success) {
      CustomSnackBar.success(
        context,
        'Đã gửi lại mã OTP! Kiểm tra Gmail hoặc mục thư rác.',
      );
      _startCooldown(res.resendCooldown);
    } else {
      CustomSnackBar.error(context, res.message);
    }
  }

  Future<void> _verifyOtpAndContinue() async {
    FocusScope.of(context).unfocus();
    final code = _otpCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      CustomSnackBar.error(context, 'Vui lòng nhập đủ 6 chữ số OTP.');
      return;
    }

    setState(() => _isLoading = true);
    final verifier = widget.verifyOtpFn ?? OtpService.verifyOtp;
    final otpCheck = await verifier(widget.email, code);
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (!otpCheck.success) {
      CustomSnackBar.error(context, otpCheck.message);
      return;
    }

    CustomSnackBar.success(context, 'Xác thực email thành công!');
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => CompleteRegistrationScreen(
          verifiedEmail: widget.email,
          authService: widget.authService,
        ),
      ),
    );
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
                currentStep: 2,
                icon: Icons.verified_user_rounded,
                title: 'Xác thực Email',
                subtitle: 'Mã 6 số có hiệu lực trong 5 phút',
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.mail_outline_rounded,
                        size: 18, color: Colors.blue.shade700),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        widget.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dongle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade800,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'Kiểm tra Gmail hoặc mục thư rác nếu chưa thấy mã',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dongle(
                        fontSize: 20,
                        color: Colors.grey.shade600,
                        height: 1.05,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              CustomTextField(
                label: 'Mã OTP 6 số',
                controller: _otpCtrl,
                icon: Icons.security_rounded,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
              ),
              const SizedBox(height: 22),
              _isLoading
                  ? const CircularProgressIndicator(color: AppColors.primary)
                  : CommonButton(
                      text: 'XÁC NHẬN OTP',
                      onPressed: _verifyOtpAndContinue,
                    ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: (_cooldownSeconds > 0 || _isResending)
                    ? null
                    : _handleResendOtp,
                child: Text(
                  _isResending
                      ? 'Đang gửi lại mã...'
                      : (_cooldownSeconds > 0
                          ? 'Gửi lại mã sau ${_cooldownSeconds}s'
                          : 'Không nhận được mã? Gửi lại OTP'),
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
      ),
    );
  }
}
