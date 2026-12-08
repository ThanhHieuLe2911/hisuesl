import 'package:hisuesl/features/learn/services/api_service.dart';

class OtpResult {
  final bool success;
  final String message;
  final int resendCooldown;

  const OtpResult({
    required this.success,
    required this.message,
    this.resendCooldown = 60,
  });
}

/// Server-side OTP client: delegates generation, Gmail SMTP delivery, TTL (5 min),
/// attempt limiting, and verification to the PHP backend (no SMTP secrets in APK).
class OtpService {
  static Future<OtpResult> sendOtp(String toEmail) async {
    final res = await ApiService.post('otp/send', {
      'email': toEmail.trim().toLowerCase(),
    });
    if (res['success'] == true) {
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : <String, dynamic>{};
      return OtpResult(
        success: true,
        message: data['message']?.toString() ?? 'Đã gửi mã OTP đến email của bạn!',
        resendCooldown: (data['resend_cooldown'] as num?)?.toInt() ?? 60,
      );
    }
    return OtpResult(
      success: false,
      message: res['error']?.toString() ??
          'Không thể gửi email OTP. Vui lòng kiểm tra kết nối máy chủ.',
    );
  }

  static Future<OtpResult> verifyOtp(String email, String otp) async {
    final res = await ApiService.post('otp/verify', {
      'email': email.trim().toLowerCase(),
      'otp': otp.trim(),
    });
    if (res['success'] == true) {
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : <String, dynamic>{};
      final verified = data['verified'] == true;
      return OtpResult(
        success: verified,
        message: data['message']?.toString() ??
            (verified ? 'Xác thực OTP thành công!' : 'Mã OTP không chính xác.'),
      );
    }
    return OtpResult(
      success: false,
      message: res['error']?.toString() ?? 'Mã OTP không chính xác hoặc đã hết hạn.',
    );
  }
}
