import 'dart:convert';
import 'dart:io';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/features/learn/services/question_service.dart';
import 'package:hisuesl/features/learn/services/topic_service.dart';

void main() {
  late HttpServer server;
  var failing = false;
  var wrongLevel = false;
  final requests = <Uri>[];
  setUp(() async {
    failing = false;
    wrongLevel = false;
    requests.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dotenv.testLoad(
        fileInput: 'API_BASE_URL=http://127.0.0.1:${server.port}/api');
    server.listen((request) async {
      requests.add(request.uri);
      request.response.headers.contentType = ContentType.json;
      if (failing) {
        request.response.statusCode = 503;
        request.response.write('{"error":"unavailable"}');
      } else if (request.uri.path.endsWith('/topics')) {
        if (request.uri.queryParameters.containsKey('id')) {
          request.response.statusCode = 404;
          request.response.write('{"error":"not found"}');
        } else {
          request.response.write(jsonEncode([
            {
              'id': 9,
              'title': 'Chủ đề mới',
              'color': '#123456',
              'cefr_level': request.uri.queryParameters['level']
            }
          ]));
        }
      } else if (request.uri.path.endsWith('/vocabularies')) {
        request.response.write(jsonEncode([
          {
            'id': 'v_new',
            'cefr_level':
                wrongLevel ? 'B2' : request.uri.queryParameters['level'],
            'word': 'Hello',
            'meaning': 'Xin chào',
            'type': 'noun'
          }
        ]));
      } else {
        request.response.write('[]');
      }
      await request.response.close();
    });
  });
  tearDown(() async => server.close(force: true));

  test('API URL normalizes trailing slash and preserves UTF-8 content',
      () async {
    expect(ApiService.baseUrl, endsWith('/api/'));
    final topics = await TopicService().getTopics(level: 'A2');
    expect(topics.single.id, 9);
    expect(topics.single.title, 'Chủ đề mới');
    expect(topics.single.vocabularies.single.meaning, 'Xin chào');
  });
  test('deleting all questions returns empty instead of mock questions',
      () async {
    expect(await QuestionService().getQuestionsByUnit(1, level: 'A2'), isEmpty);
  });
  test('deleted topic returns null instead of the first mock topic', () async {
    expect(await TopicService().getTopicById(999, level: 'A2'), isNull);
  });
  test('backend errors are visible instead of showing stale mock content',
      () async {
    failing = true;
    await expectLater(TopicService().getTopics(level: 'A2'), throwsException);
    await expectLater(
        QuestionService().getQuestionsByUnit(1, level: 'A2'), throwsException);
  });
  test('each level is sent to both topic and vocabulary endpoints', () async {
    for (final level in ['A1', 'A2', 'B1', 'B2']) {
      requests.clear();
      final topics = await TopicService().getTopics(level: level);
      expect(topics.single.cefrLevel, level);
      expect(requests.length, 2);
      expect(
          requests.every((r) => r.queryParameters['level'] == level), isTrue);
    }
  });
  test('old/mismatched backend content is rejected instead of mixed', () async {
    wrongLevel = true;
    await expectLater(
        TopicService().getTopics(level: 'A1'), throwsFormatException);
  });
  test(
      'favorites deliberately request all levels; path skips vocabulary downloads',
      () async {
    await TopicService().getAllTopics();
    expect(
        requests.every((r) => !r.queryParameters.containsKey('level')), isTrue);
    requests.clear();
    await TopicService().getTopics(level: 'A2', withVocabulary: false);
    expect(requests.length, 1);
  });
}
