import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/constants/app_colors.dart';
import '../features/learn/services/api_service.dart';

/// Hộp thoại Tầng 3: cho phép tự động dò lại máy chủ Local hoặc nhập tay địa chỉ
/// IP Wi-Fi LAN / Cloudflare Tunnel / Hosting HTTPS, xác minh `/api/health` rồi lưu vào máy.
class ServerConfigDialog extends StatefulWidget {
  const ServerConfigDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (_) => const ServerConfigDialog(),
    );
  }

  @override
  State<ServerConfigDialog> createState() => _ServerConfigDialogState();
}

class _ServerConfigDialogState extends State<ServerConfigDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: _safeCurrentBaseUrl(),
  );

  bool _checking = false;
  bool _discovering = false;
  String? _statusMessage;
  bool _statusOk = false;

  static String _safeCurrentBaseUrl() {
    try {
      return ApiService.baseUrl;
    } catch (_) {
      return 'http://127.0.0.1:8080/hisuesl_backend/api/';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _autoDiscover() async {
    if (_checking || _discovering) return;
    setState(() {
      _discovering = true;
      _statusMessage = 'Đang tự động tìm máy chủ trong mạng...';
      _statusOk = false;
    });

    final found = await ApiService.discoverLocalBackend();
    if (!mounted) return;
    if (found != null) {
      await ApiService.saveCustomBaseUrl(found);
      if (!mounted) return;
      setState(() {
        _discovering = false;
        _controller.text = found;
        _statusOk = true;
        _statusMessage = 'Đã kết nối thành công tới $found';
      });
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (mounted) Navigator.of(context).pop(true);
    } else {
      setState(() {
        _discovering = false;
        _statusOk = false;
        _statusMessage =
            'Chưa tìm thấy máy chủ Local. Hãy nhập IP Wi-Fi máy tính (vd: 192.168.1.10) hoặc bật XAMPP trước nhé.';
      });
    }
  }

  Future<void> _verifyAndSave() async {
    if (_checking || _discovering) return;
    String normalized;
    try {
      normalized = ApiService.normalizeUserInputUrl(_controller.text);
    } on FormatException catch (e) {
      setState(() {
        _statusOk = false;
        _statusMessage = e.message;
      });
      return;
    }

    setState(() {
      _checking = true;
      _statusOk = false;
      _statusMessage = 'Đang kiểm tra kết nối...';
    });

    final ok = await ApiService.probeHealth(
      normalized,
      timeout: const Duration(seconds: 4),
    );
    if (!mounted) return;

    if (ok) {
      await ApiService.saveCustomBaseUrl(normalized);
      if (!mounted) return;
      setState(() {
        _checking = false;
        _controller.text = normalized;
        _statusOk = true;
        _statusMessage = 'Kết nối máy chủ & CSDL thành công!';
      });
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted) Navigator.of(context).pop(true);
    } else {
      setState(() {
        _checking = false;
        _statusOk = false;
        _statusMessage =
            'Không kết nối được tới $normalized.\nKiểm tra Apache/MySQL đã chạy, chung Wi-Fi (hoặc đã bật adb reverse) và Tường lửa Windows mở cổng 80.';
      });
    }
  }

  Future<void> _resetToDefault() async {
    if (_checking || _discovering) return;
    await ApiService.clearCustomBaseUrl();
    await ApiService.initializeConnection(forceRediscover: true);
    if (!mounted) return;
    setState(() {
      _controller.text = _safeCurrentBaseUrl();
      _statusOk = true;
      _statusMessage = 'Đã khôi phục cấu hình mặc định.';
    });
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final busy = _checking || _discovering;
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Row(
        children: [
          const Icon(Icons.dns_rounded, color: AppColors.primary, size: 26),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Cấu hình máy chủ',
              style: GoogleFonts.dongle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: AppColors.textMain,
                height: 1.0,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Nhập IP Wi-Fi máy tính (vd: 192.168.1.10), địa chỉ USB, Cloudflare Tunnel hoặc tên miền Hosting:',
              style: GoogleFonts.dongle(
                fontSize: 21,
                color: Colors.grey.shade700,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _controller,
              enabled: !busy,
              keyboardType: TextInputType.url,
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: 'http://192.168.1.10/hisuesl_backend/api/',
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                filled: true,
                fillColor: Colors.grey.shade50,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _presetChip(
                  'USB (8080)',
                  'http://127.0.0.1:8080/hisuesl_backend/api/',
                  busy,
                ),
                _presetChip(
                  'LDPlayer',
                  'http://172.16.0.1/hisuesl_backend/api/',
                  busy,
                ),
                _presetChip(
                  'AVD',
                  'http://10.0.2.2/hisuesl_backend/api/',
                  busy,
                ),
              ],
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: _statusOk ? Colors.green.shade50 : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _statusOk
                        ? Colors.green.shade200
                        : Colors.orange.shade200,
                  ),
                ),
                child: Text(
                  _statusMessage!,
                  style: GoogleFonts.dongle(
                    fontSize: 20,
                    color: _statusOk
                        ? Colors.green.shade800
                        : Colors.orange.shade900,
                    height: 1.15,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onPressed: busy ? null : _autoDiscover,
              icon: _discovering
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.radar_rounded, size: 18),
              label: Text(
                'Tự động dò máy chủ Local',
                style: GoogleFonts.dongle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  height: 1.0,
                ),
              ),
            ),
            if (ApiService.customSavedBaseUrl != null) ...[
              const SizedBox(height: 4),
              TextButton(
                onPressed: busy ? null : _resetToDefault,
                child: Text(
                  'Khôi phục mặc định',
                  style: GoogleFonts.dongle(
                    fontSize: 21,
                    color: Colors.grey.shade600,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(false),
          child: Text(
            'HỦY',
            style: GoogleFonts.dongle(
              fontSize: 24,
              color: Colors.grey.shade700,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            shape: const StadiumBorder(),
          ),
          onPressed: busy ? null : _verifyAndSave,
          child: _checking
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  'KIỂM TRA & LƯU',
                  style: GoogleFonts.dongle(
                    fontSize: 24,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _presetChip(String label, String url, bool disabled) {
    return ActionChip(
      backgroundColor: Colors.grey.shade100,
      side: BorderSide(color: Colors.grey.shade300),
      visualDensity: VisualDensity.compact,
      label: Text(
        label,
        style: GoogleFonts.dongle(
          fontSize: 19,
          fontWeight: FontWeight.bold,
          color: AppColors.textMain,
          height: 1.0,
        ),
      ),
      onPressed: disabled
          ? null
          : () => setState(() {
                _controller.text = url;
                _statusMessage = null;
              }),
    );
  }
}
