import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/features/auth/services/auth_service.dart';
import 'package:hisuesl/widgets/user_avatar.dart';

class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String? currentAvatarUrl;
  final String? currentAvatarBase64;

  const EditProfileScreen({
    super.key,
    required this.currentName,
    this.currentAvatarUrl,
    this.currentAvatarBase64,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;

  final TextEditingController _oldPassController = TextEditingController();
  final TextEditingController _newPassController = TextEditingController();

  Uint8List? _newAvatarBytes;
  String? _newAvatarBase64;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _oldPassController.dispose();
    _newPassController.dispose();
    super.dispose();
  }

  Future<void> _pickAndCompressImage() async {
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;

      final bytes = await image.readAsBytes();
      final result = await FlutterImageCompress.compressWithList(
        bytes,
        minHeight: 300,
        minWidth: 300,
        quality: 75,
        format: CompressFormat.jpeg,
      );

      if (!mounted) return;
      setState(() {
        _newAvatarBytes = result;
        _newAvatarBase64 = base64Encode(result);
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Không thể chọn ảnh. Vui lòng kiểm tra quyền thư viện ảnh.')),
        );
      }
    }
  }

  void _showResultDialog(bool isSuccess, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: const [
              BoxShadow(
                  color: Colors.black26, blurRadius: 10, offset: Offset(0, 5))
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isSuccess ? Colors.green.shade50 : Colors.red.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isSuccess ? Icons.check_rounded : Icons.priority_high_rounded,
                  size: 40,
                  color: isSuccess ? Colors.green : Colors.red,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isSuccess ? "Thành Công!" : "Có Lỗi Xảy Ra",
                style: GoogleFonts.dongle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: isSuccess ? Colors.green : Colors.red,
                  height: 1.0,
                ),
              ),
              Text(
                message,
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                    fontSize: 26, color: Colors.grey.shade700, height: 1.1),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        isSuccess ? AppColors.primary : Colors.grey.shade300,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    if (isSuccess) {
                      Navigator.pop(context);
                    }
                  },
                  child: Text(
                    isSuccess ? "TRỞ VỀ" : "THỬ LẠI",
                    style: GoogleFonts.dongle(
                      fontSize: 28,
                      color: isSuccess ? Colors.white : Colors.black54,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    final oldPass = _oldPassController.text;
    final newPass = _newPassController.text;
    if (oldPass.isNotEmpty != newPass.isNotEmpty) {
      _showResultDialog(
        false,
        "Vui lòng nhập đầy đủ cả mật khẩu hiện tại và mật khẩu mới để đổi mật khẩu.",
      );
      return;
    }
    if (newPass.isNotEmpty && newPass.length < 6) {
      _showResultDialog(false, "Mật khẩu mới phải có ít nhất 6 ký tự.");
      return;
    }

    setState(() => _isLoading = true);

    // Validate/change password first so profile isn't partially persisted on wrong password
    if (oldPass.isNotEmpty && newPass.isNotEmpty) {
      final passRes = await AuthService().changePassword(oldPass, newPass);
      if (passRes != "Success") {
        if (mounted) {
          setState(() => _isLoading = false);
          _showResultDialog(false, passRes);
        }
        return;
      }
    }

    final res = await AuthService().updateUserProfile(
      name: _nameController.text.trim(),
      base64Image: _newAvatarBase64,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (res == "Success") {
      _showResultDialog(true, "Thông tin của bạn đã được cập nhật.");
    } else {
      _showResultDialog(false, res);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inputStyle =
        GoogleFonts.dongle(fontSize: 28, color: Colors.black, height: 1.2);
    final labelStyle =
        GoogleFonts.dongle(fontSize: 24, color: Colors.grey, height: 1.0);
    final borderStyle = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: Colors.grey.shade300),
    );

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text("Chỉnh sửa Hồ sơ",
            style: GoogleFonts.dongle(fontSize: 32, color: Colors.black)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              GestureDetector(
                onTap: _pickAndCompressImage,
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    UserAvatar(
                      previewBytes: _newAvatarBytes,
                      avatarUrl: widget.currentAvatarUrl,
                      avatarBase64: widget.currentAvatarBase64,
                      name: _nameController.text,
                      radius: 60,
                      borderColor: AppColors.primary,
                      borderWidth: 3,
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.amber,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.camera_alt_rounded,
                          color: Colors.white, size: 20),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              TextFormField(
                controller: _nameController,
                style: inputStyle,
                decoration: InputDecoration(
                  labelText: "Tên hiển thị",
                  labelStyle: labelStyle,
                  border: borderStyle,
                  enabledBorder: borderStyle,
                  prefixIcon:
                      const Icon(Icons.person_outline, color: Colors.grey),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                ),
                validator: (val) =>
                    (val == null || val.trim().isEmpty) ? "Tên không được để trống" : null,
              ),
              const SizedBox(height: 30),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Đổi mật khẩu (Không bắt buộc)",
                  style: GoogleFonts.dongle(
                      fontSize: 26,
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _oldPassController,
                obscureText: true,
                style: inputStyle,
                decoration: InputDecoration(
                  labelText: "Mật khẩu hiện tại",
                  labelStyle: labelStyle,
                  border: borderStyle,
                  enabledBorder: borderStyle,
                  prefixIcon:
                      const Icon(Icons.lock_outline, color: Colors.grey),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _newPassController,
                obscureText: true,
                style: inputStyle,
                decoration: InputDecoration(
                  labelText: "Mật khẩu mới",
                  labelStyle: labelStyle,
                  border: borderStyle,
                  enabledBorder: borderStyle,
                  prefixIcon:
                      const Icon(Icons.key_rounded, color: Colors.grey),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                ),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveChanges,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    elevation: 5,
                    shadowColor: AppColors.primary.withValues(alpha: 0.4),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                          "THAY ĐỔI",
                          style: GoogleFonts.dongle(
                            fontSize: 34,
                            fontWeight: FontWeight.w400,
                            color: Colors.white,
                            height: 1.0,
                          ),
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
