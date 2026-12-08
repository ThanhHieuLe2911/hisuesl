import 'dart:convert';
import '../../../core/models/cefr_level.dart';

enum QuestionType {
  multipleChoice,
  arrange,
  listening,
  typing,
}

class QuestionModel {
  final String? cefrLevel;
  final String id;
  final int unitId;
  final QuestionType type;
  final String questionText;

  /// Null when fetched from the hardened public `/api/questions` endpoint
  /// (answers are graded authoritatively on `POST /api/quiz/check` & `/api/quiz/submit`).
  final dynamic correctAnswer;
  final List<String>? options;
  final String? explanation;

  QuestionModel({
    this.cefrLevel,
    required this.id,
    required this.unitId,
    required this.type,
    required this.questionText,
    this.correctAnswer,
    this.options,
    this.explanation,
  });

  factory QuestionModel.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString().trim() ?? '';
    final unitId = int.tryParse(json['unit_id']?.toString() ?? '');
    if (id.isEmpty || unitId == null || unitId <= 0) {
      throw const FormatException('Question id/unit_id is invalid');
    }
    final type = _parseType(json['type']?.toString());
    final options = _stringList(json['options'], 'options');

    dynamic answer;
    if (json.containsKey('correct_answer') && json['correct_answer'] != null) {
      answer = json['correct_answer'];
      if (type == QuestionType.arrange) {
        answer = _stringList(answer, 'correct_answer');
        if (answer == null || answer.isEmpty) {
          throw const FormatException('Arrange answer must be a JSON array');
        }
      } else if (answer is! String || answer.trim().isEmpty) {
        throw const FormatException('correct_answer must be a nonempty string');
      }
    }

    if (type != QuestionType.typing &&
        (options == null || options.length < 2)) {
      throw const FormatException(
          'This question requires at least two options');
    }
    return QuestionModel(
      cefrLevel: json['cefr_level'] == null
          ? null
          : CefrLevel.require(json['cefr_level']),
      id: id,
      unitId: unitId,
      type: type,
      questionText: json['question_text'] as String? ?? '',
      correctAnswer: answer,
      options: type == QuestionType.typing ? null : options,
      explanation: json['explanation'] as String?,
    );
  }

  static List<String>? _stringList(dynamic value, String field) {
    if (value == null || value == '') return null;
    if (value is String) value = jsonDecode(value);
    if (value is! List || value.any((item) => item is! String)) {
      throw FormatException('$field must be a JSON array of strings');
    }
    return List<String>.from(value);
  }

  static QuestionType _parseType(String? type) {
    final normalized =
        type?.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
    switch (normalized) {
      case 'multiplechoice':
        return QuestionType.multipleChoice;
      case 'typing':
        return QuestionType.typing;
      case 'listening':
        return QuestionType.listening;
      case 'arrange':
        return QuestionType.arrange;
      default:
        throw FormatException('Unsupported question type: $type');
    }
  }
}
