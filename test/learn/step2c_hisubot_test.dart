import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/chatbot/models/chat_mode.dart';
import 'package:hisuesl/features/chatbot/models/conversation.dart';
import 'package:hisuesl/features/chatbot/screens/hisubot_screen.dart';
import 'package:hisuesl/features/chatbot/services/chat_history_service.dart';
import 'package:hisuesl/features/chatbot/services/user_data_service.dart';
import 'package:hisuesl/features/chatbot/widgets/conversation_list_drawer.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('ChatModeConfig & TTS English extraction', () {
    test('parses and serializes free, roleplay:1..8 and writing modes safely', () {
      expect(ChatModeConfig.parse(null).storageKey, 'free');
      expect(ChatModeConfig.parse('free').maxChars, 500);

      final rp = ChatModeConfig.parse('roleplay:4');
      expect(rp.mode, HisubotMode.roleplay);
      expect(rp.topicId, 4);
      expect(rp.topic.title, 'Mua sắm');
      expect(rp.storageKey, 'roleplay:4');
      expect(rp.drawerBadge, 'Đóng vai • Mua sắm');
      expect(rp.maxChars, 500);

      // Invalid topic ID clamps safely to 1
      expect(ChatModeConfig.parse('roleplay:99').topicId, 1);

      final wr = ChatModeConfig.parse('writing');
      expect(wr.mode, HisubotMode.writing);
      expect(wr.storageKey, 'writing');
      expect(wr.maxChars, 1500);
    });

    test('extractEnglishForTts isolates only English dialogue in Role-play and blockquote in Writing', () {
      const roleplayReply = '''
Hello! Welcome to our shop. Are you looking for a jacket or a shirt today?

---
- Gợi ý sửa: "I want buy shirt" → **I want to buy a shirt.**
- Bạn có thể đáp: "I'm looking for a blue shirt, please."
''';
      final extractedRp = ChatModeConfig.extractEnglishForTts(
        roleplayReply,
        HisubotMode.roleplay,
      );
      expect(
        extractedRp,
        'Hello! Welcome to our shop. Are you looking for a jacket or a shirt today?',
      );

      const writingReply = '''
### 1. Đánh giá & Điểm số
- Điểm: **7.5/10** (phù hợp mức B1)

### 2. Bản viết đã sửa
> Yesterday I went to school with my friend and we played football together.

### 3. Lỗi cần chú ý & Giải thích
- `go` → **went** (thì quá khứ đơn vì có Yesterday)
''';
      final extractedWr = ChatModeConfig.extractEnglishForTts(
        writingReply,
        HisubotMode.writing,
      );
      expect(
        extractedWr,
        'Yesterday I went to school with my friend and we played football together.',
      );

      // Pure Vietnamese refusal returns null (hides English TTS button)
      expect(
        ChatModeConfig.extractEnglishForTts(
          'Xin lỗi, mình chỉ hỗ trợ học tiếng Anh thôi nhé!',
          HisubotMode.roleplay,
        ),
        isNull,
      );
    });

    test('ChatQuotaInfo parses server quota JSON', () {
      final q = ChatQuotaInfo.fromJson({
        'remaining_today': 54,
        'daily_limit': 60,
        'per_hour': {'remaining': 20, 'limit': 25},
      });
      expect(q.remainingToday, 54);
      expect(q.dailyLimit, 60);
      expect(q.remainingHour, 20);
      expect(q.hourLimit, 25);
    });
  });

  group('HisubotScreen & Drawer Widget Tests (360px)', () {
    testWidgets(
        'HisubotScreen switches between Gia sư, Đóng vai (8 topics) and Sửa bài viết cleanly at 360px',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_chat'), signedIn: true);
      await db.collection('users').doc('u_chat').set({
        'uid': 'u_chat',
        'name': 'Minh',
        'level': 'B1',
        'learnedUnits': [1, 4],
      });

      final historyService = ChatHistoryService(firestore: db, auth: auth);
      final userService = UserDataService(firestore: db, auth: auth);

      await tester.pumpWidget(
        MaterialApp(
          home: HisubotScreen(
            chatHistoryService: historyService,
            userDataService: userService,
            fetchQuotaOnInit: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Gia sư'), findsOneWidget);
      expect(find.text('Đóng vai'), findsOneWidget);
      expect(find.text('Sửa bài viết'), findsOneWidget);

      // Switch to Role-play -> shows 8 topic chips and updates Firestore mode
      await tester.tap(find.text('Đóng vai'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Chào hỏi'), findsOneWidget);

      // Select topic 4 ("Mua sắm") inside the horizontal topic ListView
      final topicScrollable = find.descendant(
        of: find.byType(ListView).first,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Mua sắm'),
        150,
        scrollable: topicScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mua sắm'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final convsAfterRp = await db
          .collection('users')
          .doc('u_chat')
          .collection('conversations')
          .get();
      expect(convsAfterRp.docs.first.data()['mode'], 'roleplay:4');

      // Switch to Writing Feedback mode
      await tester.tap(find.text('Sửa bài viết'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final convsAfterWr = await db
          .collection('users')
          .doc('u_chat')
          .collection('conversations')
          .get();
      expect(convsAfterWr.docs.first.data()['mode'], 'writing');
    });

    testWidgets(
        'HisubotScreen shows English TTS button on Role-play reply and reads ONLY English text',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = FakeFirebaseFirestore();
      final auth =
          MockFirebaseAuth(mockUser: MockUser(uid: 'u_tts'), signedIn: true);
      await db.collection('users').doc('u_tts').set({
        'uid': 'u_tts',
        'name': 'Minh',
        'level': 'A2',
        'learnedUnits': [4],
      });

      final now = Timestamp.now();
      final convRef = await db
          .collection('users')
          .doc('u_tts')
          .collection('conversations')
          .add({
        'title': 'Đóng vai: Mua sắm',
        'mode': 'roleplay:4',
        'createdAt': now,
        'updatedAt': now,
      });
      await convRef.collection('messages').add({
        'text': 'Hello! Can I help you find a nice jacket?\n\n---\n- Gợi ý: "Yes, please."',
        'isUser': false,
        'timestamp': now,
      });

      String? spokenText;
      await tester.pumpWidget(
        MaterialApp(
          home: HisubotScreen(
            chatHistoryService: ChatHistoryService(firestore: db, auth: auth),
            userDataService: UserDataService(firestore: db, auth: auth),
            fetchQuotaOnInit: false,
            onSpeakEnglish: (t) async => spokenText = t,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Nghe tiếng Anh'), findsOneWidget);

      await tester.tap(find.text('Nghe tiếng Anh'));
      await tester.pumpAndSettle();
      expect(spokenText, 'Hello! Can I help you find a nice jacket?');
    });

    testWidgets('ConversationListDrawer displays mode badges cleanly at 360px',
        (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime.now();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ConversationListDrawer(
              conversations: [
                Conversation(
                  id: 'c1',
                  title: 'Hỏi từ vựng',
                  mode: 'free',
                  createdAt: now,
                  updatedAt: now,
                ),
                Conversation(
                  id: 'c2',
                  title: 'Đóng vai: Mua sắm',
                  mode: 'roleplay:4',
                  createdAt: now,
                  updatedAt: now,
                ),
                Conversation(
                  id: 'c3',
                  title: 'Sửa đoạn văn B1',
                  mode: 'writing',
                  createdAt: now,
                  updatedAt: now,
                ),
              ],
              currentConversationId: 'c2',
              onCreateNew: () {},
              onSelectConversation: (_) {},
              onDeleteConversation: (_) {},
              onRenameConversation: (_, __) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Gia sư'), findsOneWidget);
      expect(find.text('Đóng vai • Mua sắm'), findsOneWidget);
      expect(find.text('Sửa bài viết'), findsOneWidget);
    });

    test('ChatSpamGuardStatus parses server payload and formats countdown', () {
      final quota = ChatQuotaInfo.fromJson({
        'remaining_today': 55,
        'daily_limit': 60,
        'per_hour': {'remaining': 20, 'limit': 25},
        'spam_guard': {
          'is_banned': true,
          'ban_stage': 4,
          'ban_minutes': 240,
          'remaining_seconds': 3665,
          'in_probation': false,
          'probation_remaining_seconds': 0,
          'warning_count': 0,
          'warnings_before_ban': 2,
          'last_spam_reason': 'Tin nhắn chứa ký tự lặp liên tiếp quá 4 lần.',
        },
      });

      expect(quota.remainingToday, 55);
      expect(quota.spamGuard, isNotNull);
      expect(quota.spamGuard!.isBanned, isTrue);
      expect(quota.spamGuard!.banStage, 4);
      expect(quota.spamGuard!.banMinutes, 240);
      expect(quota.spamGuard!.remainingSeconds, 3665);
      expect(ChatSpamGuardStatus.formatCountdown(3665), '01:01:05');
      expect(ChatSpamGuardStatus.formatCountdown(1199), '19:59');
      expect(ChatSpamGuardStatus.formatCountdown(0), '00:00');
    });
  });
}
