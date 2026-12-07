import '../../../core/models/cefr_level.dart';

class UnitProgress {
  final bool vocabularyCompleted;
  final bool quizPassed;
  const UnitProgress(
      {this.vocabularyCompleted = false, this.quizPassed = false});

  factory UnitProgress.fromJson(Map<String, dynamic> data) => UnitProgress(
        vocabularyCompleted: data['vocabularyCompleted'] == true,
        quizPassed: data['quizPassed'] == true,
      );

  static String documentId(int topicId, String level) {
    if (topicId < 1) throw ArgumentError.value(topicId);
    return '${topicId}_${CefrLevel.require(level)}';
  }
}
