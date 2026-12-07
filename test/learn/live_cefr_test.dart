// Opt-in, read-only integration test: local PHP + real MySQL + Flutter parsers.
import 'dart:io';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisuesl/core/models/cefr_level.dart';
import 'package:hisuesl/features/learn/models/question_model.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/features/learn/services/topic_service.dart';
import 'package:hisuesl/features/learn/services/question_service.dart';

void main() {
  const enabled = bool.fromEnvironment('LIVE_CEFR');
  test(
      'real PHP/MySQL content works through Flutter for all 32 topic-level groups',
      () async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    final php = Platform.environment['PHP_BINARY'] ?? r'C:\xampp\php\php.exe';
    final externalUrl = Platform.environment['LIVE_CEFR_URL'];
    final server = externalUrl == null
        ? await Process.start(php, [
            '-S',
            '127.0.0.1:$port',
            '-t',
            'backend',
            'backend/dev_router.php'
          ])
        : null;
    server?.stdout.drain<void>();
    server?.stderr.drain<void>();
    try {
      dotenv.testLoad(
          fileInput:
              'API_BASE_URL=${externalUrl ?? 'http://127.0.0.1:$port/api/'}');
      var ready = false;
      for (var i = 0; i < 30; i++) {
        final response = await ApiService.get('health');
        if (response['success'] == true) {
          ready = true;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(ready, isTrue, reason: 'local MySQL and PHP must be available');
      final idsByLevel = <String, Set<String>>{};
      for (final level in CefrLevel.codes) {
        final topics = await TopicService().getTopics(level: level);
        expect(topics.length, greaterThanOrEqualTo(8));
        idsByLevel[level] = {};
        for (final topic in topics.where((t) => t.id <= 8)) {
          expect(topic.cefrLevel, level);
          expect(topic.vocabularies.length, greaterThanOrEqualTo(15));
          expect(topic.vocabularyCount, topic.vocabularies.length);
          expect(topic.vocabularies.every((v) => v.cefrLevel == level), isTrue);
          idsByLevel[level]!.addAll(topic.vocabularies.map((v) => v.id));
          final questions = await QuestionService()
              .getQuestionsByUnit(topic.id, level: level);
          expect(questions.length, greaterThanOrEqualTo(10));
          expect(topic.questionCount, questions.length);
          expect(questions.map((q) => q.type).toSet(),
              QuestionType.values.toSet());
          for (final q in questions) {
            if (q.type == QuestionType.multipleChoice ||
                q.type == QuestionType.listening) {
              expect(q.options, contains(q.correctAnswer));
            } else if (q.type == QuestionType.arrange) {
              final available = List<String>.from(q.options!);
              for (final token in q.correctAnswer as List) {
                expect(available.remove(token), isTrue,
                    reason: 'arrange chips must reproduce the stored answer');
              }
            } else {
              expect(q.options, isNull);
            }
          }
        }
      }
      for (final a in CefrLevel.codes)
        for (final b in CefrLevel.codes) {
          if (a != b)
            expect(idsByLevel[a]!.intersection(idsByLevel[b]!), isEmpty);
        }
      // Favorites retain access to pending old IDs as well as all four levels.
      final all = await TopicService().getAllTopics();
      expect(
          all.expand((t) => t.vocabularies).any((v) => v.id == 'v1_1'), isTrue);
      expect(all.expand((t) => t.vocabularies).any((v) => v.cefrLevel == null),
          isTrue);
    } finally {
      server?.kill();
      if (server != null) await server.exitCode;
    }
  },
      skip: !enabled
          ? 'Run with --dart-define=LIVE_CEFR=true after migration'
          : false);
}
