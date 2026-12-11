import 'dart:convert';
import 'dart:io';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hisuesl/features/learn/models/topic_model.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/features/learn/services/topic_service.dart';
import 'package:hisuesl/features/learn/widgets/level_topics_view.dart';

class _AlwaysFailTopicService extends TopicService {
  @override
  Future<List<TopicModel>> getTopics(
      {required String level, bool withVocabulary = true}) {
    return Future.error(Exception('Server unreachable'));
  }
}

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

  group('Client Error UX Guard (No ServerConfig UI on end-user devices)', () {
    testWidgets(
        'LevelTopicsView shows only retry message and hides server config UI on error',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_err'), signedIn: true);
      await db.doc('users/u_err').set({'level': 'B1'});

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LevelTopicsView(
              firestore: db,
              auth: auth,
              topicService: _AlwaysFailTopicService(),
              builder: (_, level, topics, progress) => const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Không tải được học liệu. Nhấn để thử lại.'),
          findsOneWidget);
      expect(find.text('Cấu hình máy chủ'), findsNothing);
      expect(find.text('Kết nối máy chủ'), findsNothing);
    });
  });
}
