import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/features/auth/screens/onboarding_screen.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/features/home/screens/home_screen.dart';
import 'package:hisuesl/widgets/common_button.dart';
import 'package:hisuesl/widgets/custom_textfield.dart';
import 'package:hisuesl/widgets/custom_snackbar.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    FocusScope.of(context).unfocus();

    if (_emailCtrl.text.trim().isEmpty || _passCtrl.text.trim().isEmpty) {
      CustomSnackBar.error(context, "Vui lòng nhập đầy đủ Email và Mật khẩu!");
      return;
    }

    setState(() => _isLoading = true);
    final result = await AuthService()
        .loginDetailed(_emailCtrl.text.trim(), _passCtrl.text.trim());
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result.user != null) {
      bool needsOnboarding = false;
      try {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(result.user!.uid)
            .get()
            .timeout(const Duration(seconds: 5));
        needsOnboarding = CefrLevel.parse(doc.data()?['level']) == null;
      } catch (_) {}

      if (!mounted) return;
      CustomSnackBar.success(context, "Đăng nhập thành công!");

      Future.delayed(const Duration(milliseconds: 450), () {
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => needsOnboarding
                ? const OnboardingScreen()
                : const HomeScreen(),
          ),
        );
      });
    } else {
      CustomSnackBar.error(
          context, result.error ?? "Email hoặc mật khẩu không đúng!");
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final sentEmail = await showDialog<String>(
      context: context,
      builder: (_) => ForgotPasswordDialog(
        initialEmail: _emailCtrl.text.trim(),
      ),
    );
    if (sentEmail != null && sentEmail.isNotEmpty && mounted) {
      CustomSnackBar.success(
        context,
        "Đã gửi liên kết đặt lại mật khẩu tới $sentEmail!",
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
        centerTitle: true,
        title: Text(
          "Đăng nhập",
          style: GoogleFonts.dongle(
            fontSize: 40,
            color: AppColors.textMain,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: Navigator.canPop(context)
            ? IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: AppColors.textMain),
          onPressed: () => Navigator.pop(context),
        )
            : null,
      ),
      body: SingleChildScrollView(
        // Thêm padding bottom để tránh bị sát cạnh dưới quá khi bàn phím hiện lên
        padding: const EdgeInsets.fromLTRB(24.0, 0, 24.0, 24.0),
        child: Column(
          children: [
            const SizedBox(height: 10),

            // --- MASCOT ---
            Container(
              height: 120,
              width: 120,
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Icon(Icons.pets_rounded, size: 60, color: AppColors.primary),
              ),
            ),

            const SizedBox(height: 10),

            Text(
              "Chào mừng trở lại!",
              style: GoogleFonts.dongle(
                  fontSize: 32,
                  color: AppColors.textMain,
                  fontWeight: FontWeight.bold
              ),
            ),

            const SizedBox(height: 40), // Tăng khoảng cách một chút cho thoáng

            // --- INPUT FIELDS ---
            CustomTextField(
              label: "Email",
              controller: _emailCtrl,
              icon: Icons.email_rounded,
            ),
            const SizedBox(height: 20),
            CustomTextField(
              label: "Mật khẩu",
              controller: _passCtrl,
              icon: Icons.lock_rounded,
              obscureText: true,
            ),

            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _showForgotPasswordDialog,
                child: Text(
                  "Quên mật khẩu?",
                  style: GoogleFonts.dongle(
                    fontSize: 24,
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // --- NÚT ĐĂNG NHẬP ---
            _isLoading
                ? const CircularProgressIndicator(color: AppColors.primary)
                : CommonButton(
              text: "ĐĂNG NHẬP",
              onPressed: _handleLogin,
            ),

            // Khoảng cách hợp lý trước footer sau khi xóa nút Google
            const SizedBox(height: 40),

            // --- FOOTER ---
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                    "Chưa có tài khoản? ",
                    style: GoogleFonts.dongle(fontSize: 24, color: AppColors.textLight)
                ),
                GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4.0),
                    child: Text(
                      "Đăng ký ngay",
                      style: GoogleFonts.dongle(
                          fontSize: 24,
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog riêng quản lý vòng đời `TextEditingController` trong `State.dispose()`
/// để tránh lỗi dispose sớm khi dialog đang chạy animation đóng.
class ForgotPasswordDialog extends StatefulWidget {
  final String initialEmail;
  final Future<String> Function(String email)? onSendReset;

  const ForgotPasswordDialog({
    super.key,
    this.initialEmail = '',
    this.onSendReset,
  });

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  late final TextEditingController _emailCtrl =
      TextEditingController(text: widget.initialEmail);
  bool _sending = false;
  String? _errorText;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _errorText = "Vui lòng nhập địa chỉ email hợp lệ!");
      return;
    }
    setState(() {
      _sending = true;
      _errorText = null;
    });
    final sender = widget.onSendReset ?? AuthService().sendPasswordReset;
    final res = await sender(email);
    if (!mounted) return;
    if (res == 'Success') {
      Navigator.of(context).pop(email);
    } else {
      setState(() {
        _sending = false;
        _errorText = res;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        "Quên mật khẩu",
        style: GoogleFonts.dongle(
          fontSize: 34,
          fontWeight: FontWeight.bold,
          color: AppColors.textMain,
          height: 1.0,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Nhập email tài khoản của bạn để nhận liên kết đặt lại mật khẩu:",
              style: GoogleFonts.dongle(
                fontSize: 23,
                color: Colors.grey.shade700,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emailCtrl,
              enabled: !_sending,
              keyboardType: TextInputType.emailAddress,
              style: GoogleFonts.dongle(
                fontSize: 26,
                color: AppColors.textMain,
                height: 1.1,
              ),
              decoration: InputDecoration(
                hintText: "example@email.com",
                hintStyle: GoogleFonts.dongle(
                  fontSize: 25,
                  color: Colors.grey.shade400,
                  height: 1.1,
                ),
                errorText: _errorText,
                errorStyle: GoogleFonts.dongle(
                  fontSize: 21,
                  color: Colors.red,
                  height: 1.05,
                ),
                prefixIcon: const Icon(
                  Icons.email_outlined,
                  color: AppColors.primary,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide:
                      const BorderSide(color: AppColors.primary, width: 2),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: Text(
            "HỦY",
            style: GoogleFonts.dongle(
              fontSize: 25,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: _sending ? null : _submit,
          child: _sending
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  "GỬI EMAIL",
                  style: GoogleFonts.dongle(
                    fontSize: 25,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ],
    );
  }
}