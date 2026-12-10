import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/widgets/server_config_dialog.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.resetRuntimeStateForTest();
  });

  tearDown(() {
    ApiService.resetRuntimeStateForTest();
  });

  group('ApiService 3-tier Connection Architecture', () {
    test('detects public HTTPS production URLs vs private/local URLs accurately',
        () {
      expect(
          ApiService.isProductionHttpsUrl('https://hisuesl.id.vn/api/'), isTrue);
      expect(
          ApiService.isProductionHttpsUrl(
              'https://demo.trycloudflare.com/hisuesl_backend/api/'),
          isTrue);

      // Local / private / plain HTTP must NEVER be treated as Tier 1 production
      expect(
          ApiService.isProductionHttpsUrl(
              'http://172.16.0.1/hisuesl_backend/api/'),
          isFalse);
      expect(
          ApiService.isProductionHttpsUrl('https://192.168.1.10/api/'), isFalse);
      expect(
          ApiService.isProductionHttpsUrl('https://localhost/api/'), isFalse);
      expect(
          ApiService.isProductionHttpsUrl('https://127.0.0.1:8080/api/'),
          isFalse);
      expect(ApiService.isProductionHttpsUrl('http://hisuesl.id.vn/api/'),
          isFalse);
    });

    test('normalizes shorthand LAN IPs, folder paths and HTTPS domains cleanly',
        () {
      expect(
        ApiService.normalizeUserInputUrl('192.168.1.15'),
        'http://192.168.1.15/hisuesl_backend/api/',
      );
      expect(
        ApiService.normalizeUserInputUrl('http://192.168.1.15/hisuesl_backend'),
        'http://192.168.1.15/hisuesl_backend/api/',
      );
      expect(
        ApiService.normalizeUserInputUrl('https://hisuesl.id.vn'),
        'https://hisuesl.id.vn/api/',
      );
      expect(
        ApiService.normalizeUserInputUrl('hisuesl.id.vn'),
        'https://hisuesl.id.vn/api/',
      );
      expect(
        () => ApiService.normalizeUserInputUrl('   '),
        throwsFormatException,
      );
    });

    test('Tier 1: production HTTPS skips local probing completely', () async {
      dotenv.testLoad(
        fileInput: 'API_BASE_URL=https://hisuesl.id.vn/api/',
      );
      int probeCalls = 0;
      ApiService.healthProbeOverride = (url, timeout) async {
        probeCalls++;
        return false;
      };

      final active = await ApiService.initializeConnection();
      expect(active, 'https://hisuesl.id.vn/api/');
      expect(ApiService.baseUrl, 'https://hisuesl.id.vn/api/');
      expect(probeCalls, 0);
    });

    test(
        'Tier 2: parallel local auto-discovery picks first healthy bridge (USB 127.0.0.1:8080 when LDPlayer 172.16.0.1 is unreachable)',
        () async {
      dotenv.testLoad(
        fileInput: 'API_BASE_URL=http://172.16.0.1/hisuesl_backend/api/',
      );
      ApiService.healthProbeOverride = (url, timeout) async {
        if (url == 'http://127.0.0.1:8080/hisuesl_backend/api/') {
          return true;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return false;
      };

      final active = await ApiService.initializeConnection();
      expect(active, 'http://127.0.0.1:8080/hisuesl_backend/api/');
      expect(ApiService.baseUrl, 'http://127.0.0.1:8080/hisuesl_backend/api/');
    });

    test(
        'Tier 3: saveCustomBaseUrl persists across reloads and clearCustomBaseUrl resets',
        () async {
      dotenv.testLoad(
        fileInput: 'API_BASE_URL=http://172.16.0.1/hisuesl_backend/api/',
      );
      final saved = await ApiService.saveCustomBaseUrl('192.168.1.25');
      expect(saved, 'http://192.168.1.25/hisuesl_backend/api/');
      expect(ApiService.baseUrl, 'http://192.168.1.25/hisuesl_backend/api/');

      // Simulate app restart reading back from SharedPreferences
      ApiService.resetRuntimeStateForTest();
      ApiService.healthProbeOverride = (url, timeout) async =>
          url == 'http://192.168.1.25/hisuesl_backend/api/';

      final restored = await ApiService.initializeConnection();
      expect(restored, 'http://192.168.1.25/hisuesl_backend/api/');

      await ApiService.clearCustomBaseUrl();
      expect(ApiService.customSavedBaseUrl, isNull);
    });

    test('probeHealth verifies real HTTP 200 JSON {status:ok, database:connected}',
        () async {
      final prev = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = prev);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        req.response.headers.contentType = ContentType.json;
        if (req.uri.path == '/good/api/health') {
          req.response.write(
              jsonEncode({'status': 'ok', 'database': 'connected'}));
        } else {
          req.response.write(jsonEncode({'status': 'error'}));
        }
        await req.response.close();
      });

      expect(
        await ApiService.probeHealth(
            'http://127.0.0.1:${server.port}/good/api/'),
        isTrue,
      );
      expect(
        await ApiService.probeHealth(
            'http://127.0.0.1:${server.port}/bad/api/'),
        isFalse,
      );
    });
  });

  group('ServerConfigDialog Widget Tests (360px)', () {
    testWidgets(
        'renders cleanly at 360px, verifies healthy URL and saves custom override',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      dotenv.testLoad(
        fileInput: 'API_BASE_URL=http://172.16.0.1/hisuesl_backend/api/',
      );
      ApiService.healthProbeOverride = (url, timeout) async =>
          url == 'http://192.168.1.88/hisuesl_backend/api/';

      bool? dialogResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async {
                  dialogResult = await ServerConfigDialog.show(ctx);
                },
                child: const Text('OPEN_CFG'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('OPEN_CFG'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Cấu hình máy chủ'), findsOneWidget);
      expect(find.text('USB (8080)'), findsOneWidget);
      expect(find.text('LDPlayer'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '192.168.1.88');
      await tester.tap(find.text('KIỂM TRA & LƯU'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(dialogResult, isTrue);
      expect(ApiService.baseUrl, 'http://192.168.1.88/hisuesl_backend/api/');
    });
  });
}
