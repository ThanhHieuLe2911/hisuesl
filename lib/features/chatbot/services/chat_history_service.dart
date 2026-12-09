import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/conversation.dart';

class ChatHistoryService {
  ChatHistoryService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get _uid {
    if (_auth.currentUser == null) {
      throw Exception('User chưa đăng nhập');
    }
    return _auth.currentUser!.uid;
  }

  CollectionReference get _conversationsCollection =>
      _db.collection('users').doc(_uid).collection('conversations');

  DocumentReference _conversationDoc(String id) =>
      _conversationsCollection.doc(id);

  CollectionReference _messagesCollection(String conversationId) =>
      _conversationDoc(conversationId).collection('messages');

  Stream<List<Conversation>> getConversations() {
    return _conversationsCollection
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Conversation(
          id: doc.id,
          title: data['title'] as String? ?? 'Đoạn chat mới',
          createdAt:
              (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          updatedAt:
              (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          mode: (data['mode'] as String?) ?? 'free',
        );
      }).toList();
    });
  }

  Future<List<Conversation>> getConversationsOnce() async {
    try {
      final snapshot = await _conversationsCollection
          .orderBy('updatedAt', descending: true)
          .get();
      return snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Conversation(
          id: doc.id,
          title: data['title'] as String? ?? 'Đoạn chat mới',
          createdAt:
              (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          updatedAt:
              (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          mode: (data['mode'] as String?) ?? 'free',
        );
      }).toList();
    } catch (e) {
      if (kDebugMode) debugPrint('Lỗi lấy conversations: $e');
      return [];
    }
  }

  Stream<List<Conversation>> getConversationsStream() => getConversations();

  Future<Conversation> createConversation({
    String mode = 'free',
    String? title,
  }) async {
    final now = DateTime.now();
    final conversations = await getConversationsOnce();
    final newTitle =
        (title != null && title.trim().isNotEmpty) ? title.trim() : 'Đoạn chat ${conversations.length + 1}';

    final docRef = await _conversationsCollection.add({
      'title': newTitle,
      'createdAt': Timestamp.fromDate(now),
      'updatedAt': Timestamp.fromDate(now),
      'mode': mode,
    });

    return Conversation(
      id: docRef.id,
      title: newTitle,
      createdAt: now,
      updatedAt: now,
      mode: mode,
    );
  }

  Future<void> updateConversationMode(
      String conversationId, String mode) async {
    try {
      await _conversationDoc(conversationId).update({
        'mode': mode,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (kDebugMode) debugPrint('Lỗi cập nhật mode conversation: $e');
    }
  }

  /// Deletes a conversation and all its messages in safe 400-doc batches (supports >500 messages).
  Future<void> deleteConversation(String conversationId) async {
    try {
      final messagesSnapshot = await _messagesCollection(conversationId).get();
      final docs = messagesSnapshot.docs;
      const chunkSize = 400;
      for (var i = 0; i < docs.length; i += chunkSize) {
        final batch = _db.batch();
        final end = (i + chunkSize < docs.length) ? i + chunkSize : docs.length;
        for (var j = i; j < end; j++) {
          batch.delete(docs[j].reference);
        }
        await batch.commit();
      }
      await _conversationDoc(conversationId).delete();
    } catch (e) {
      if (kDebugMode) debugPrint('Lỗi xóa conversation: $e');
    }
  }

  Future<void> renameConversation(String conversationId, String newTitle) async {
    try {
      await _conversationDoc(conversationId).update({
        'title': newTitle.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (kDebugMode) debugPrint('Lỗi đổi tên conversation: $e');
    }
  }

  Stream<List<ChatMessage>> loadMessages(String conversationId) {
    return _messagesCollection(conversationId)
        .orderBy('timestamp', descending: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return ChatMessage(
          text: data['text'] as String? ?? '',
          isUser: data['isUser'] as bool? ?? false,
          timestamp: (data['timestamp'] as Timestamp?)?.toDate(),
        );
      }).toList();
    });
  }

  Future<void> saveMessage(
      String conversationId, String text, bool isUser) async {
    try {
      await _messagesCollection(conversationId).add({
        'text': text,
        'isUser': isUser,
        'timestamp': FieldValue.serverTimestamp(),
      });

      await _conversationDoc(conversationId).update({
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (kDebugMode) debugPrint('Lỗi lưu message: $e');
    }
  }
}
