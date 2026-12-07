import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:hisuesl/features/learn/models/topic_model.dart';
import 'package:hisuesl/features/learn/services/topic_service.dart';
import 'package:hisuesl/features/learn/widgets/level_topics_view.dart';

class ControlledTopics extends TopicService {
  final requests = <String>[];
  final pending = <String, Completer<List<TopicModel>>>{};
  @override
  Future<List<TopicModel>> getTopics(
      {required String level, bool withVocabulary = true}) {
    requests.add(level);
    return pending.putIfAbsent(level, Completer<List<TopicModel>>.new).future;
  }

  void complete(String level) => pending[level]!.complete([
        TopicModel(
            id: 1,
            title: 'Topic $level',
            description: '',
            imagePath: '',
            color: Colors.green,
            vocabularies: [],
            cefrLevel: level,
            vocabularyCount: 15,
            questionCount: 10),
      ]);
}

void main() {
  testWidgets('profile changes discard a late response from the previous level',
      (tester) async {
    final db = FakeFirebaseFirestore();
    final auth = MockFirebaseAuth(mockUser: MockUser(uid: 'u'), signedIn: true);
    final topics = ControlledTopics();
    await db.doc('users/u').set({
      'level': 'Sơ cấp (A2)',
      'learnedUnits': [1]
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: LevelTopicsView(
      firestore: db,
      auth: auth,
      topicService: topics,
      builder: (_, level, data, progress) => Text(
          '${data.single.title}; unlocked=${progress[1]?.vocabularyCompleted == true}'),
    ))));
    await tester.pump();
    await tester.pump();
    expect(topics.requests, ['A2']);
    await db.doc('users/u').update({'level': 'B2'});
    await tester.pump();
    await tester.pump();
    topics.complete('B2');
    await tester.pumpAndSettle();
    expect(find.text('Topic B2; unlocked=false'), findsOneWidget);
    topics.complete('A2');
    await tester.pumpAndSettle();
    expect(find.text('Topic B2; unlocked=false'), findsOneWidget);
    expect(find.textContaining('Topic A2'), findsNothing);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(find.textContaining('Học / ôn tập'), findsNothing);
    expect(topics.requests, ['A2', 'B2']);
    expect((await db.doc('users/u').get()).data()!['level'], 'B2');
    await db
        .doc('users/u/unitProgress/1_B2')
        .set({'topicId': 1, 'cefrLevel': 'B2', 'vocabularyCompleted': true});
    await tester.pumpAndSettle();
    expect(find.text('Topic B2; unlocked=true'), findsOneWidget);
  });

  testWidgets('unknown profile does not guess a level or write to the profile',
      (tester) async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u').set({'level': 'Chưa chọn'});
    final topics = ControlledTopics();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: LevelTopicsView(
      firestore: db,
      auth: MockFirebaseAuth(mockUser: MockUser(uid: 'u'), signedIn: true),
      topicService: topics,
      builder: (_, level, data, progress) => Text(data.single.title),
    ))));
    await tester.pumpAndSettle();
    expect(topics.requests, isEmpty);
    expect(find.text('Vui lòng cập nhật trình độ trong hồ sơ để học tiếp.'),
        findsOneWidget);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect((await db.doc('users/u').get()).data()!['level'], 'Chưa chọn');
    await db.doc('users/u').update({'level': 'A2'});
    await tester.pump();
    await tester.pump();
    expect((await db.doc('users/u').get()).data()!['level'], 'A2');
    topics.complete('A2');
    await tester.pumpAndSettle();
    expect(find.text('Topic A2'), findsOneWidget);
  });

  testWidgets(
      'failed requests can be retried repeatedly without async setState errors',
      (tester) async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u').set({'level': 'Trung cấp (B1)'});
    final topics = ControlledTopics();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: LevelTopicsView(
      firestore: db,
      auth: MockFirebaseAuth(mockUser: MockUser(uid: 'u'), signedIn: true),
      topicService: topics,
      builder: (_, level, data, progress) => Text(data.single.title),
    ))));
    await tester.pump();
    await tester.pump();
    for (var attempt = 0; attempt < 2; attempt++) {
      topics.pending['B1']!.completeError(TimeoutException('API unavailable'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      topics.pending.remove('B1');
      await tester.tap(find.text('Không tải được học liệu. Nhấn để thử lại.'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    }
    topics.complete('B1');
    await tester.pumpAndSettle();
    expect(find.text('Topic B1'), findsOneWidget);
    expect(topics.requests, ['B1', 'B1', 'B1']);
    expect(tester.takeException(), isNull);
  });
}
