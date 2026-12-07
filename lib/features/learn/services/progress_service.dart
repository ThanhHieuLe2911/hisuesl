import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/models/cefr_level.dart';
import '../models/unit_progress.dart';

class ProgressService {
  ProgressService({FirebaseFirestore? firestore, String Function()? userId})
      : _db = firestore ?? FirebaseFirestore.instance,
        _userId =
            userId ?? (() => FirebaseAuth.instance.currentUser?.uid ?? '');
  final FirebaseFirestore _db;
  final String Function() _userId;
  DocumentReference<Map<String, dynamic>> get user {
    final uid = _userId();
    if (uid.isEmpty) throw StateError('Vui lòng đăng nhập.');
    return _db.collection('users').doc(uid);
  }

  Stream<Map<int, UnitProgress>> watch(String level) {
    final code = CefrLevel.require(level);
    // Only a small collection (topic x level); no composite index needed.
    return user.collection('unitProgress').snapshots().map((snapshot) => {
          for (final doc in snapshot.docs)
            if (doc.data()['cefrLevel'] == code && doc.data()['topicId'] is int)
              doc.data()['topicId'] as int: UnitProgress.fromJson(doc.data()),
        });
  }

  Future<void> completeVocabulary(int topicId, String level) async {
    final code = CefrLevel.require(level);
    final ref = user;
    final batch = _db.batch();
    batch.set(
        ref
            .collection('unitProgress')
            .doc(UnitProgress.documentId(topicId, code)),
        {
          'topicId': topicId,
          'cefrLevel': code,
          'vocabularyCompleted': true,
          'vocabularyCompletedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true));
    // Legacy aggregate remains usable by profile/achievements, never unlocks levels.
    batch.update(ref, {
      'learnedUnits': FieldValue.arrayUnion([topicId])
    });
    await batch.commit();
  }
}
