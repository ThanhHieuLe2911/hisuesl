import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
      : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  User? get currentUser => _auth.currentUser;

  /// Writes ONLY non-PII public fields to `leaderboard/{uid}` (never `email`).
  Future<void> syncPublicLeaderboard({
    required String uid,
    required String name,
    required int totalPoints,
    String? avatarUrl,
    String? avatarBase64,
    String? level,
    int dayStreak = 0,
  }) async {
    try {
      final payload = <String, dynamic>{
        'uid': uid,
        'name': name.isEmpty ? 'Người học HisuESL' : name,
        'totalPoints': totalPoints < 0 ? 0 : totalPoints,
        'dayStreak': dayStreak < 0 ? 0 : dayStreak,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (avatarUrl != null && avatarUrl.isNotEmpty) {
        payload['avatarUrl'] = avatarUrl;
        payload['avatarBase64'] = null;
      } else if (avatarBase64 != null && avatarBase64.isNotEmpty) {
        payload['avatarBase64'] = avatarBase64;
      }
      final parsedLevel = CefrLevel.parse(level);
      if (parsedLevel != null) {
        payload['level'] = parsedLevel;
      }
      await _firestore
          .collection('leaderboard')
          .doc(uid)
          .set(payload, SetOptions(merge: true));
    } catch (e) {
      if (kDebugMode) debugPrint('[Leaderboard Sync] $e');
    }
  }

  /// Syncs current Firebase user profile to MySQL (`POST /api/users/sync`) and public `leaderboard/{uid}`.
  /// Returns `false` if the backend explicitly rejects the user as locked (HTTP 403).
  Future<bool> syncCurrentUserToBackend() async {
    final user = _auth.currentUser;
    if (user == null) return true;
    try {
      final doc = await _firestore.collection('users').doc(user.uid).get();
      final data = doc.data() ?? <String, dynamic>{};

      final name = (data['name'] as String?) ?? user.displayName ?? 'Người học';
      final email = (data['email'] as String?) ?? user.email ?? '';
      final totalPoints = (data['totalPoints'] as num?)?.toInt() ?? 0;
      final points = (data['points'] as num?)?.toInt() ?? 0;
      final dayStreak = (data['dayStreak'] as num?)?.toInt() ?? 0;
      final hearts = (data['hearts'] as num?)?.toInt() ?? 5;
      final level = data['level'] as String?;
      final avatarUrl = data['avatarUrl'] as String?;
      final avatarBase64 = data['avatarBase64'] as String?;

      // Ensure existing users also have `totalPoints` & public leaderboard doc
      if (doc.exists && !data.containsKey('totalPoints')) {
        await _firestore
            .collection('users')
            .doc(user.uid)
            .update({'totalPoints': 0});
      }
      await syncPublicLeaderboard(
        uid: user.uid,
        name: name,
        totalPoints: totalPoints,
        avatarUrl: avatarUrl,
        avatarBase64: avatarBase64,
        level: level,
        dayStreak: dayStreak,
      );

      final res = await ApiService.post(
        'users/sync',
        {
          'email': email,
          'display_name': name,
          'cefr_level': level ?? '',
          'avatar_url': avatarUrl ?? '',
          'points': points,
          'total_points': totalPoints,
          'day_streak': dayStreak,
          'hearts': hearts,
        },
        auth: true,
      );
      if (res['statusCode'] == 403) {
        return false;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[User Sync] $e');
    }
    return true;
  }

  /// Đăng ký tài khoản Firebase + khởi tạo hồ sơ Firestore + public Leaderboard + đồng bộ MySQL
  Future<User?> register(String email, String password, String name) async {
    final result = await registerDetailed(email, password, name);
    return result.user;
  }

  /// Đăng ký tài khoản kèm thông báo lỗi tiếng Việt rõ ràng
  Future<({User? user, String? error})> registerDetailed(
      String email, String password, String name) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user;
      if (user != null) {
        await _firestore.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'email': email.trim(),
          'name': name.trim(),
          'createdAt': DateTime.now(),
          'level': 'Chưa chọn',
          'hearts': 5,
          'points': 0,
          'totalPoints': 0,
          'dayStreak': 0,
          'learnedUnits': <int>[],
          'achievements': <String>[],
          'claimedLevelChests': <String>[],
          'avatarUrl': null,
          'avatarBase64': null,
        });

        await syncPublicLeaderboard(
          uid: user.uid,
          name: name.trim(),
          totalPoints: 0,
          dayStreak: 0,
        );
        await syncCurrentUserToBackend();
      }
      return (user: user, error: null);
    } on FirebaseAuthException catch (e) {
      if (kDebugMode) debugPrint("Lỗi Đăng ký FirebaseAuth: ${e.code}");
      switch (e.code) {
        case 'email-already-in-use':
          return (
            user: null,
            error: 'Email này đã được đăng ký. Vui lòng đăng nhập.',
          );
        case 'invalid-email':
          return (user: null, error: 'Địa chỉ email không hợp lệ.');
        case 'weak-password':
          return (
            user: null,
            error: 'Mật khẩu quá yếu. Vui lòng chọn mật khẩu mạnh hơn.',
          );
        case 'network-request-failed':
          return (
            user: null,
            error: 'Không có kết nối mạng. Vui lòng thử lại.',
          );
        default:
          return (
            user: null,
            error: 'Đăng ký thất bại. Vui lòng thử lại sau.',
          );
      }
    } catch (e) {
      if (kDebugMode) debugPrint("Lỗi Đăng ký: $e");
      return (
        user: null,
        error: 'Đăng ký thất bại. Vui lòng thử lại sau.',
      );
    }
  }

  /// Đăng nhập Firebase + đồng bộ hồ sơ sang backend (tự chặn nếu Admin đã khóa tài khoản)
  Future<User?> login(String email, String password) async {
    final result = await loginDetailed(email, password);
    return result.user;
  }

  Future<({User? user, String? error})> loginDetailed(
      String email, String password) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = credential.user;
      if (user != null) {
        final allowed = await syncCurrentUserToBackend();
        if (!allowed) {
          await _auth.signOut();
          return (
            user: null,
            error: 'Tài khoản của bạn đã bị quản trị viên tạm khóa.'
          );
        }
      }
      return (user: user, error: null);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found' ||
          e.code == 'wrong-password' ||
          e.code == 'invalid-credential') {
        return (user: null, error: 'Sai email hoặc mật khẩu!');
      }
      if (e.code == 'user-disabled') {
        return (user: null, error: 'Tài khoản đã bị vô hiệu hóa.');
      }
      return (user: null, error: e.message ?? 'Đăng nhập thất bại.');
    } catch (e) {
      if (kDebugMode) debugPrint("Lỗi Đăng nhập: $e");
      return (user: null, error: 'Đăng nhập thất bại. Vui lòng thử lại.');
    }
  }

  Future<void> logout() async {
    await _auth.signOut();
  }

  Future<String> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      return 'Success';
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        return 'Không tìm thấy tài khoản với email này.';
      }
      if (e.code == 'invalid-email') {
        return 'Địa chỉ email không hợp lệ.';
      }
      return e.message ?? 'Không thể gửi email đặt lại mật khẩu.';
    } catch (e) {
      return 'Không thể gửi email đặt lại mật khẩu.';
    }
  }

  /// Cập nhật tên và/hoặc upload ảnh đại diện lên PHP Server (`POST /api/avatar`)
  /// Thay thế hoàn toàn việc lưu chuỗi Base64 nặng lên Firestore.
  Future<String> updateUserProfile({
    required String name,
    String? base64Image,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return "User not found";

      final updateData = <String, dynamic>{'name': name};
      String? uploadedAvatarUrl;

      if (base64Image != null && base64Image.isNotEmpty) {
        final uploadRes = await ApiService.post(
          'avatar',
          {'image_base64': base64Image},
          auth: true,
        );
        if (uploadRes['success'] != true) {
          return uploadRes['error']?.toString() ??
              'Không thể tải ảnh đại diện lên máy chủ.';
        }
        final data = uploadRes['data'] as Map<String, dynamic>?;
        uploadedAvatarUrl = data?['avatar_url']?.toString();
        if (uploadedAvatarUrl == null || uploadedAvatarUrl.isEmpty) {
          return 'Máy chủ không trả về đường dẫn ảnh hợp lệ.';
        }
        updateData['avatarUrl'] = uploadedAvatarUrl;
        updateData['avatarBase64'] = null;
      }

      await _firestore.collection('users').doc(user.uid).update(updateData);
      await syncCurrentUserToBackend();
      return "Success";
    } catch (e) {
      return e.toString();
    }
  }

  /// Đổi mật khẩu (hỗ trợ cả `wrong-password` và `invalid-credential`)
  Future<String> changePassword(
      String currentPassword, String newPassword) async {
    try {
      final user = _auth.currentUser;
      if (user == null) return "User not found";
      if (user.email == null) return "Email not found";

      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: currentPassword,
      );

      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(newPassword);
      return "Success";
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        return "Mật khẩu hiện tại không đúng";
      }
      if (e.code == 'weak-password') {
        return "Mật khẩu mới quá yếu (cần ít nhất 6 ký tự).";
      }
      if (e.code == 'too-many-requests') {
        return "Thao tác quá nhiều lần, vui lòng thử lại sau.";
      }
      return e.message ?? "Lỗi đổi mật khẩu";
    } catch (e) {
      return e.toString();
    }
  }
}
