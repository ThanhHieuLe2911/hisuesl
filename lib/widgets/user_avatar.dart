import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';

/// Displays learner avatar supporting:
/// 1. Local preview bytes (e.g. newly picked photo before upload)
/// 2. Server-hosted `avatarUrl` (resolved against PHP backend root)
/// 3. Legacy `avatarBase64` (backward compatibility for existing accounts)
/// 4. Clean initials fallback (no external placeholder URL)
class UserAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String? avatarBase64;
  final Uint8List? previewBytes;
  final String name;
  final double radius;
  final Color? borderColor;
  final double borderWidth;

  const UserAvatar({
    super.key,
    this.avatarUrl,
    this.avatarBase64,
    this.previewBytes,
    this.name = '',
    this.radius = 24,
    this.borderColor,
    this.borderWidth = 0,
  });

  Widget _buildInitials() {
    final trimmed = name.trim();
    final letter = trimmed.isNotEmpty ? trimmed.substring(0, 1).toUpperCase() : '?';
    return Container(
      color: AppColors.primary.withValues(alpha: 0.14),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          fontSize: radius * 0.9,
          fontWeight: FontWeight.bold,
          color: AppColors.primary,
        ),
      ),
    );
  }

  Widget _buildBase64Fallback() {
    if (avatarBase64 != null && avatarBase64!.isNotEmpty) {
      try {
        final bytes = base64Decode(avatarBase64!);
        return Image.memory(
          bytes,
          fit: BoxFit.cover,
          width: radius * 2,
          height: radius * 2,
          errorBuilder: (_, __, ___) => _buildInitials(),
        );
      } catch (_) {}
    }
    return _buildInitials();
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (previewBytes != null && previewBytes!.isNotEmpty) {
      content = Image.memory(
        previewBytes!,
        fit: BoxFit.cover,
        width: radius * 2,
        height: radius * 2,
        errorBuilder: (_, __, ___) => _buildInitials(),
      );
    } else {
      final resolved = ApiService.resolveMediaUrl(avatarUrl);
      if (resolved != null && resolved.isNotEmpty) {
        content = Image.network(
          resolved,
          fit: BoxFit.cover,
          width: radius * 2,
          height: radius * 2,
          errorBuilder: (_, __, ___) => _buildBase64Fallback(),
        );
      } else {
        content = _buildBase64Fallback();
      }
    }

    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: borderWidth > 0 && borderColor != null
            ? Border.all(color: borderColor!, width: borderWidth)
            : null,
      ),
      child: ClipOval(child: content),
    );
  }
}
