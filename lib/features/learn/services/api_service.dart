import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiService {
  static const _definedUrl = String.fromEnvironment('API_BASE_URL');

  /// Optional test hook to override Firebase ID Token provider in unit tests.
  static Future<String?> Function()? tokenProviderOverride;

  static String get baseUrl {
    final envUrl = dotenv.isInitialized ? dotenv.env['API_BASE_URL'] : null;
    final url = (_definedUrl.isNotEmpty
            ? _definedUrl
            : envUrl ?? 'http://10.0.2.2:8080/api/')
        .trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasAuthority ||
        !const ['http', 'https'].contains(uri.scheme) ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const FormatException('API_BASE_URL must be an HTTP(S) API URL');
    }
    return url.endsWith('/') ? url : '$url/';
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
          await client.send(request).timeout(const Duration(seconds: 30));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final rawBody = await response.stream.bytesToString();
        String message = 'Lỗi máy chủ (${response.statusCode})';
        try {
          final parsed = json.decode(rawBody);
          if (parsed is Map<String, dynamic> && parsed['error'] != null) {
            message = parsed['error'].toString();
          }
        } catch (_) {}
        throw Exception(message);
      }

      var buffer = '';
      await for (final chunk in response.stream
          .transform(utf8.decoder)
          .timeout(const Duration(seconds: 30))) {
        buffer += chunk;
        while (true) {
          final nl = buffer.indexOf('\n');
          if (nl == -1) break;
          final line = buffer.substring(0, nl).trim();
          buffer = buffer.substring(nl + 1);
          if (!line.startsWith('data:')) continue;
          final payloadStr = line.substring(5).trim();
          if (payloadStr.isEmpty || payloadStr == '[DONE]') continue;
          try {
            final event = json.decode(payloadStr);
            if (event is Map<String, dynamic>) {
              if (event['error'] != null) {
                throw Exception(event['error'].toString());
              }
              final text = event['text'];
              if (text is String && text.isNotEmpty) {
                yield text;
              }
              if (event['done'] == true) {
                onDoneEvent?.call(event);
                return;
              }
            }
          } catch (e) {
            if (e is Exception && !e.toString().contains('FormatException')) {
              rethrow;
            }
          }
        }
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
