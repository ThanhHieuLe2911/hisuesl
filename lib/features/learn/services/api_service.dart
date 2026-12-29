import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Structured error returned by the server-side Hisubot chat endpoint (e.g. spam warning or ban).
class ChatApiException implements Exception {
  final String message;
  final int statusCode;
  final String? spamAction; // 'warning' | 'banned' | null
  final String? spamCode;
  final Map<String, dynamic>? spamGuard;
  final Map<String, dynamic>? quota;

  const ChatApiException(
    this.message, {
    required this.statusCode,
    this.spamAction,
    this.spamCode,
    this.spamGuard,
    this.quota,
  });

  @override
  String toString() => message;
}

/// Kiến trúc kết nối Backend 3 tầng cho cả đa máy Local lẫn Hosting Production:
/// - Tầng 1 (Production HTTPS): Nếu `--dart-define=API_BASE_URL` hoặc `.env` trỏ tới URL HTTPS
///   công khai, dùng thẳng không chạy bước dò local (0ms overhead).
/// - Tầng 2 (Auto-Discovery Local): Khi chạy local, ping song song `/api/health` qua các cầu nối
///   chuẩn (`127.0.0.1:8080` USB adb reverse, `172.16.0.1` LDPlayer, `10.0.2.2` AVD, `localhost`,
///   cùng URL trong `.env`/URL đã lưu) và khóa endpoint đầu tiên trả `{"status":"ok","database":"connected"}`.
/// - Tầng 3 (Cấu hình nhanh trong App): Cho phép người dùng nhập IP Wi-Fi LAN / Cloudflare Tunnel /
///   Hosting URL, xác minh `/api/health` rồi lưu bền vững vào `SharedPreferences`.
class ApiService {
  static const _definedUrl = String.fromEnvironment('API_BASE_URL');
  static const String customUrlPrefKey = 'hisuesl_custom_api_base_url';

  /// Optional test hook to override Firebase ID Token provider in unit tests.
  static Future<String?> Function()? tokenProviderOverride;

  /// Optional test hook to override health probe HTTP check in unit tests.
  static Future<bool> Function(String candidateUrl, Duration timeout)?
      healthProbeOverride;

  static String? _customSavedBaseUrl;
  static String? _discoveredBaseUrl;
  static bool _connectionInitialized = false;

  /// Trả về URL gốc cấu hình tĩnh từ `--dart-define` hoặc `.env` (chưa áp dụng override/auto-discovery).
  static String get configuredBaseUrl {
    final envUrl = dotenv.isInitialized ? dotenv.env['API_BASE_URL'] : null;
    final raw = (_definedUrl.isNotEmpty
            ? _definedUrl
            : envUrl ?? 'http://10.0.2.2/hisuesl_backend/api/')
        .trim();
    return normalizeApiBaseUrl(raw);
  }

  /// Kiểm tra một URL có phải endpoint Hosting HTTPS công khai hay không (Tầng 1).
  static bool isProductionHttpsUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https' || !uri.hasAuthority) {
      return false;
    }
    final host = uri.host.toLowerCase();
    if (host.isEmpty ||
        host == 'localhost' ||
        host == '::1' ||
        host.startsWith('127.') ||
        host.startsWith('10.') ||
        host.startsWith('192.168.') ||
        RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(host)) {
      return false;
    }
    return true;
  }

  /// `true` khi cấu hình tĩnh đã trỏ thẳng lên Hosting HTTPS công khai.
  static bool get isProductionConfigured {
    try {
      return isProductionHttpsUrl(configuredBaseUrl);
    } catch (_) {
      return false;
    }
  }

  static String? get customSavedBaseUrl => _customSavedBaseUrl;
  static String? get discoveredBaseUrl => _discoveredBaseUrl;

  /// Chuẩn hóa và xác thực nghiêm ngặt một API Base URL (dùng cho `.env` & `--dart-define`).
  static String normalizeApiBaseUrl(String raw) {
    final url = raw.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasAuthority ||
        !const ['http', 'https'].contains(uri.scheme.toLowerCase()) ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('API_BASE_URL must be an HTTP(S) API URL');
    }
    return url.endsWith('/') ? url : '$url/';
  }

  /// Chuẩn hóa thân thiện cho URL người dùng gõ tay trong hộp thoại "Cấu hình máy chủ" (Tầng 3):
  /// - Cho phép gõ tắt IP LAN (vd `192.168.1.15` -> `http://192.168.1.15/hisuesl_backend/api/`),
  /// - Cho phép gõ gốc thư mục backend (vd `http://192.168.1.15/hisuesl_backend` -> `.../api/`),
  /// - Hoặc domain HTTPS đầy đủ (vd `https://hisuesl.id.vn` -> `https://hisuesl.id.vn/api/`).
  static String normalizeUserInputUrl(String raw) {
    var input = raw.trim();
    if (input.isEmpty) {
      throw const FormatException('Vui lòng nhập địa chỉ máy chủ.');
    }

    // Nếu người dùng gõ trần IP / host chưa có http:// hoặc https://
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(input)) {
      final isLocalIpOrHost =
          RegExp(r'^(localhost|\d{1,3}(\.\d{1,3}){3})(:\d+)?(/.*)?$',
                  caseSensitive: false)
              .hasMatch(input);
      input = '${isLocalIpOrHost ? 'http' : 'https'}://$input';
    }

    final uri = Uri.tryParse(input);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.trim().isEmpty ||
        !const ['http', 'https'].contains(uri.scheme.toLowerCase()) ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException(
        'Địa chỉ máy chủ chưa đúng định dạng (ví dụ: http://192.168.1.10/hisuesl_backend/api/).',
      );
    }

    var normalized = input.endsWith('/') ? input : '$input/';
    final path = uri.path.trim();
    final isBareHost = path.isEmpty || path == '/';

    if (isBareHost) {
      if (isProductionHttpsUrl(normalized)) {
        normalized = '${normalized}api/';
      } else {
        normalized = '${normalized}hisuesl_backend/api/';
      }
    } else if (!normalized.toLowerCase().endsWith('/api/')) {
      normalized = '${normalized}api/';
    }

    return normalizeApiBaseUrl(normalized);
  }

  static String get baseUrl {
    // Ưu tiên Tầng 3 nếu người dùng chủ động lưu máy chủ tùy chỉnh
    if (_customSavedBaseUrl != null && _customSavedBaseUrl!.isNotEmpty) {
      return _customSavedBaseUrl!;
    }
    // Ưu tiên Tầng 1 nếu đã cấu hình Hosting HTTPS công khai
    final configured = configuredBaseUrl;
    if (isProductionHttpsUrl(configured)) {
      return configured;
    }
    // Ưu tiên Tầng 2 nếu đã dò được máy chủ Local hoạt động
    if (_discoveredBaseUrl != null && _discoveredBaseUrl!.isNotEmpty) {
      return _discoveredBaseUrl!;
    }
    return configured;
  }

  /// Danh sách các địa chỉ Local chuẩn cần ping song song ở Tầng 2 (không trùng lặp).
  static List<String> localCandidateUrls({
    String? configuredUrl,
    String? savedUrl,
  }) {
    final rawList = <String>[
      if (savedUrl != null && savedUrl.trim().isNotEmpty) savedUrl,
      if (configuredUrl != null && configuredUrl.trim().isNotEmpty)
        configuredUrl,
      'http://127.0.0.1:8080/hisuesl_backend/api/',
      'http://172.16.0.1/hisuesl_backend/api/',
      'http://10.0.2.2/hisuesl_backend/api/',
      'http://10.0.2.2:8080/hisuesl_backend/api/',
      'http://localhost/hisuesl_backend/api/',
      'http://127.0.0.1/hisuesl_backend/api/',
      'http://127.0.0.1:8080/api/',
    ];

    final seen = <String>{};
    final result = <String>[];
    for (final raw in rawList) {
      try {
        final norm = normalizeApiBaseUrl(raw);
        if (seen.add(norm)) result.add(norm);
      } catch (_) {}
    }
    return result;
  }

  /// Kiểm tra một địa chỉ API có phản hồi `GET /health` -> `{"status":"ok","database":"connected"}` hay không.
  static Future<bool> probeHealth(
    String candidateApiBaseUrl, {
    Duration timeout = const Duration(milliseconds: 1800),
  }) async {
    String normalized;
    try {
      normalized = normalizeApiBaseUrl(candidateApiBaseUrl);
    } catch (_) {
      return false;
    }

    if (healthProbeOverride != null) {
      return healthProbeOverride!(normalized, timeout);
    }

    try {
      final res = await http
          .get(
            Uri.parse('${normalized}health'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(timeout);
      if (res.statusCode != 200) return false;
      final decoded = _tryDecodeJson(res.bodyBytes);
      return decoded is Map<String, dynamic> &&
          decoded['status'] == 'ok' &&
          decoded['database'] == 'connected';
    } catch (_) {
      return false;
    }
  }

  /// Khởi tạo kết nối 3 tầng lúc mở App:
  /// - Đọc URL tùy chỉnh đã lưu trong `SharedPreferences` (nếu có).
  /// - Nếu Tầng 1 là Production HTTPS (và không có override tùy chỉnh) -> dùng thẳng, bỏ qua dò local.
  /// - Ngược lại chạy Tầng 2 ping song song `/api/health` và khóa ngay endpoint đầu tiên khỏe mạnh.
  static Future<String> initializeConnection({
    Duration probeTimeout = const Duration(milliseconds: 1800),
    bool forceRediscover = false,
  }) async {
    if (_connectionInitialized && !forceRediscover) {
      return baseUrl;
    }

    // 1. Tải URL tùy chỉnh (Tầng 3) nếu người dùng từng cấu hình tay
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(customUrlPrefKey);
      if (saved != null && saved.trim().isNotEmpty) {
        _customSavedBaseUrl = normalizeApiBaseUrl(saved);
      } else {
        _customSavedBaseUrl = null;
      }
    } catch (_) {}

    // 2. Nếu có URL tùy chỉnh và khỏe -> dùng ngay
    if (_customSavedBaseUrl != null) {
      if (isProductionHttpsUrl(_customSavedBaseUrl!) ||
          await probeHealth(_customSavedBaseUrl!, timeout: probeTimeout)) {
        _connectionInitialized = true;
        if (kDebugMode) {
          debugPrint('[Learning API] Active (Tier 3 saved): $_customSavedBaseUrl');
        }
        return _customSavedBaseUrl!;
      }
      // URL tùy chỉnh cũ không phản hồi (vd đổi mạng Wi-Fi LAN) -> tạm dò lại Local tự động
    }

    // 3. Tầng 1: Production HTTPS công khai -> bỏ qua hoàn toàn bước dò Local
    final configured = configuredBaseUrl;
    if (_customSavedBaseUrl == null && isProductionHttpsUrl(configured)) {
      _connectionInitialized = true;
      if (kDebugMode) {
        debugPrint('[Learning API] Active (Tier 1 production): $configured');
      }
      return configured;
    }

    // 4. Tầng 2: Dò song song các cầu nối Local chuẩn
    final found = await discoverLocalBackend(probeTimeout: probeTimeout);
    _connectionInitialized = true;
    if (found != null) {
      if (kDebugMode) {
        debugPrint('[Learning API] Active (Tier 2 auto-discovered): $found');
      }
      return found;
    }

    if (kDebugMode) {
      debugPrint('[Learning API] Fallback configured URL: $baseUrl');
    }
    return baseUrl;
  }

  /// Ping song song toàn bộ ứng viên Local và trả về ngay endpoint đầu tiên phản hồi khỏe mạnh
  /// (không phải chờ các IP không liên quan hết timeout).
  static Future<String?> discoverLocalBackend({
    List<String>? customCandidates,
    Duration probeTimeout = const Duration(milliseconds: 1800),
  }) async {
    String? configured;
    try {
      configured = configuredBaseUrl;
    } catch (_) {}

    final candidates = customCandidates ??
        localCandidateUrls(
          configuredUrl: configured,
          savedUrl: _customSavedBaseUrl,
        );
    if (candidates.isEmpty) return null;

    final completer = Completer<String?>();
    int remaining = candidates.length;

    for (final candidate in candidates) {
      probeHealth(candidate, timeout: probeTimeout).then((ok) {
        if (ok && !completer.isCompleted) {
          _discoveredBaseUrl = candidate;
          // Nếu đang bị kẹt URL tùy chỉnh cũ không nối được thì ưu tiên URL mới dò thấy
          if (_customSavedBaseUrl != null && _customSavedBaseUrl != candidate) {
            _customSavedBaseUrl = null;
          }
          completer.complete(candidate);
          return;
        }
        remaining--;
        if (remaining <= 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      });
    }

    return completer.future;
  }

  /// Lưu URL máy chủ tùy chỉnh vào `SharedPreferences` (Tầng 3).
  static Future<String> saveCustomBaseUrl(String rawUrl) async {
    final normalized = normalizeUserInputUrl(rawUrl);
    _customSavedBaseUrl = normalized;
    _discoveredBaseUrl = normalized;
    _connectionInitialized = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(customUrlPrefKey, normalized);
    } catch (_) {}
    return normalized;
  }

  /// Xóa URL tùy chỉnh để quay về cấu hình mặc định (`.env` / tự động dò Local).
  static Future<void> clearCustomBaseUrl() async {
    _customSavedBaseUrl = null;
    _discoveredBaseUrl = null;
    _connectionInitialized = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(customUrlPrefKey);
    } catch (_) {}
  }

  @visibleForTesting
  static void resetRuntimeStateForTest() {
    _customSavedBaseUrl = null;
    _discoveredBaseUrl = null;
    _connectionInitialized = false;
    healthProbeOverride = null;
    tokenProviderOverride = null;
  }

  /// Resolves relative media paths (e.g. `uploads/avatars/abc.jpg?v=123`) against backend root.
  static String? resolveMediaUrl(String? path) {
    if (path == null) return null;
    final trimmed = path.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final apiRoot = baseUrl;
    final serverRoot = apiRoot.endsWith('/api/')
        ? apiRoot.substring(0, apiRoot.length - 4)
        : apiRoot;
    final cleanPath = trimmed.startsWith('/') ? trimmed.substring(1) : trimmed;
    return '$serverRoot$cleanPath';
  }

  static Future<String?> _getIdToken() async {
    if (tokenProviderOverride != null) {
      return tokenProviderOverride!();
    }
    try {
      return await FirebaseAuth.instance.currentUser?.getIdToken();
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, String>> _buildHeaders({bool auth = false}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth) {
      final token = await _getIdToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  static String _extractError(http.Response response) {
    try {
      final decoded = json.decode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic> && decoded['error'] != null) {
        return decoded['error'].toString();
      }
    } catch (_) {}
    return 'HTTP ${response.statusCode}';
  }

  static Future<Map<String, dynamic>> get(
    String endpoint, {
    bool auth = false,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    Uri? requestUri;
    try {
      requestUri = Uri.parse('$baseUrl$endpoint');
      final headers = await _buildHeaders(auth: auth);
      final response =
          await http.get(requestUri, headers: headers).timeout(timeout);

      if (response.statusCode == 200) {
        final data = json.decode(utf8.decode(response.bodyBytes));
        if (data is List) {
          return {
            'success': true,
            'statusCode': 200,
            'data': data,
            'isList': true,
          };
        }
        if (data is Map<String, dynamic> && !data.containsKey('error')) {
          return {
            'success': true,
            'statusCode': 200,
            'data': data,
            'isList': false,
          };
        }
        return {
          'success': false,
          'statusCode': response.statusCode,
          'error': 'Invalid API response',
        };
      } else {
        final err = _extractError(response);
        if (kDebugMode) {
          debugPrint('[Learning API] GET $requestUri: ${response.statusCode} $err');
        }
        return {
          'success': false,
          'statusCode': response.statusCode,
          'error': err,
        };
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Learning API] GET $requestUri: $e');
      return {'success': false, 'statusCode': 0, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body, {
    bool auth = false,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    Uri? requestUri;
    try {
      requestUri = Uri.parse('$baseUrl$endpoint');
      final headers = await _buildHeaders(auth: auth);
      final response = await http
          .post(
            requestUri,
            headers: headers,
            body: json.encode(body),
          )
          .timeout(timeout);

      final decoded = _tryDecodeJson(response.bodyBytes);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {
          'success': true,
          'statusCode': response.statusCode,
          'data': decoded,
          'isList': decoded is List,
        };
      }
      final err = (decoded is Map<String, dynamic> && decoded['error'] != null)
          ? decoded['error'].toString()
          : 'HTTP ${response.statusCode}';
      if (kDebugMode) {
        debugPrint('[Learning API] POST $requestUri: ${response.statusCode} $err');
      }
      return {
        'success': false,
        'statusCode': response.statusCode,
        'error': err,
        'data': decoded,
      };
    } catch (e) {
      if (kDebugMode) debugPrint('[Learning API] POST $requestUri: $e');
      return {
        'success': false,
        'statusCode': 0,
        'error': 'Không kết nối được tới máy chủ. Vui lòng thử lại.',
      };
    }
  }

  /// Sends a POST request expecting Server-Sent Events (`data: {"text": "..."}`).
  /// Yields incremental text chunks and throws descriptive messages on server/network errors.
  static Stream<String> postSseStream(
    String endpoint,
    Map<String, dynamic> body, {
    bool auth = true,
    void Function(Map<String, dynamic> event)? onDoneEvent,
  }) async* {
    final client = http.Client();
    try {
      final requestUri = Uri.parse('$baseUrl$endpoint');
      final headers = await _buildHeaders(auth: auth);
      headers['Accept'] = 'text/event-stream';

      final request = http.Request('POST', requestUri)
        ..headers.addAll(headers)
        ..body = json.encode(body);

      final response =
          await client.send(request).timeout(const Duration(seconds: 35));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final rawBody = await response.stream.bytesToString();
        String message = 'Lỗi máy chủ (${response.statusCode})';
        String? spamAction;
        String? spamCode;
        Map<String, dynamic>? spamGuard;
        Map<String, dynamic>? quota;
        try {
          final parsed = json.decode(rawBody);
          if (parsed is Map<String, dynamic>) {
            if (parsed['error'] != null) {
              message = parsed['error'].toString();
            }
            if (parsed['spam_action'] is String) {
              spamAction = parsed['spam_action'] as String;
            }
            if (parsed['spam_code'] is String) {
              spamCode = parsed['spam_code'] as String;
            }
            if (parsed['spam_guard'] is Map<String, dynamic>) {
              spamGuard = parsed['spam_guard'] as Map<String, dynamic>;
            }
            if (parsed['quota'] is Map<String, dynamic>) {
              quota = parsed['quota'] as Map<String, dynamic>;
            }
          }
        } catch (_) {}
        throw ChatApiException(
          message,
          statusCode: response.statusCode,
          spamAction: spamAction,
          spamCode: spamCode,
          spamGuard: spamGuard,
          quota: quota,
        );
      }

      var buffer = '';
      var receivedDone = false;
      var yieldedAnyText = false;

      Map<String, dynamic>? parseEventLine(String rawLine) {
        final line = rawLine.trim();
        if (!line.startsWith('data:')) return null;
        final payloadStr = line.substring(5).trim();
        if (payloadStr.isEmpty || payloadStr == '[DONE]') return null;
        try {
          final parsed = json.decode(payloadStr);
          return parsed is Map<String, dynamic> ? parsed : null;
        } on FormatException {
          return null;
        }
      }

      await for (final chunk in response.stream
          .transform(utf8.decoder)
          .timeout(const Duration(seconds: 40))) {
        buffer += chunk;
        while (true) {
          final nl = buffer.indexOf('\n');
          if (nl == -1) break;
          final rawLine = buffer.substring(0, nl);
          buffer = buffer.substring(nl + 1);
          final event = parseEventLine(rawLine);
          if (event == null) continue;
          if (event['error'] != null) {
            throw Exception(event['error'].toString());
          }
          final text = event['text'];
          if (text is String && text.isNotEmpty) {
            yieldedAnyText = true;
            yield text;
          }
          if (event['done'] == true) {
            receivedDone = true;
            onDoneEvent?.call(event);
            return;
          }
        }
      }

      // Flush any trailing SSE line that didn't end with a newline
      if (buffer.trim().isNotEmpty) {
        final event = parseEventLine(buffer);
        if (event != null) {
          if (event['error'] != null) {
            throw Exception(event['error'].toString());
          }
          final text = event['text'];
          if (text is String && text.isNotEmpty) {
            yieldedAnyText = true;
            yield text;
          }
          if (event['done'] == true) {
            receivedDone = true;
            onDoneEvent?.call(event);
            return;
          }
        }
      }

      if (!receivedDone) {
        throw Exception(
          yieldedAnyText
              ? 'Kết nối tới Hisubot bị ngắt trước khi hoàn tất phản hồi.'
              : 'Không nhận được phản hồi đầy đủ từ Hisubot. Bạn vui lòng thử lại nhé.',
        );
      }
    } on TimeoutException {
      throw Exception(
          'Hisubot phản hồi quá lâu, bạn vui lòng thử gửi lại sau ít giây nhé.');
    } finally {
      client.close();
    }
  }

  static dynamic _tryDecodeJson(List<int> bodyBytes) {
    try {
      return json.decode(utf8.decode(bodyBytes));
    } catch (_) {
      return null;
    }
  }
}
