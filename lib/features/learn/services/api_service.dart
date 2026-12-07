import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiService {
  static const _definedUrl = String.fromEnvironment('API_BASE_URL');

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

  static Future<Map<String, dynamic>> get(String endpoint) async {
    Uri? requestUri;
    try {
      requestUri = Uri.parse('$baseUrl$endpoint');
      final response = await http.get(
        requestUri,
        headers: {'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(utf8.decode(response.bodyBytes));
        if (data is List) {
          return {'success': true, 'data': data, 'isList': true};
        }
        if (data is Map<String, dynamic> && !data.containsKey('error')) {
          return {'success': true, 'data': data, 'isList': false};
        }
        return {'success': false, 'error': 'Invalid API response'};
      } else {
        if (kDebugMode)
          debugPrint('[Learning API] $requestUri: HTTP ${response.statusCode}');
        return {'success': false, 'error': 'HTTP ${response.statusCode}'};
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[Learning API] $requestUri: $e');
      return {'success': false, 'error': e.toString()};
    }
  }
}
