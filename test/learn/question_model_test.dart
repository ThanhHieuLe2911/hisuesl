import 'package:flutter_test/flutter_test.dart';
import 'package:hisuesl/features/learn/models/question_model.dart';

void main() {
  Map<String, dynamic> question([String type = 'multipleChoice']) => {
        'id': 'q_example',
        'unit_id': '9',
        'type': type,
        'question_text': 'Chọn nghĩa',
        'correct_answer': 'Xin chào',
        'options': ['Xin chào', 'Tạm biệt'],
      };

  final aliases = {
    QuestionType.multipleChoice: [
      'multipleChoice',
      'multiplechoice',
      'multiple_choice',
      'Multiple Choice',
      ' MULTIPLE-CHOICE ',
    ],
    QuestionType.typing: ['typing', 'Typing', ' TYPING '],
    QuestionType.listening: ['listening', 'Listening', ' LISTENING '],
    QuestionType.arrange: ['arrange', 'Arrange', ' ARRANGE '],
  };
  for (final entry in aliases.entries) {
    for (final alias in entry.value) {
      test('maps $alias to ${entry.key.name}', () {
        final payload = question(alias);
        if (entry.key == QuestionType.arrange) {
          payload['correct_answer'] = ['Xin chào', 'Tạm biệt'];
        }
        final model = QuestionModel.fromJson(payload);
        expect(model.type, entry.key);
        expect(model.unitId, 9);
        if (entry.key == QuestionType.typing) {
          expect(model.options, isNull);
        }
      });
    }
  }
  test('unknown type and invalid IDs fail explicitly', () {
    expect(
        () => QuestionModel.fromJson(question('essay')), throwsFormatException);
    expect(() => QuestionModel.fromJson({...question(), 'unit_id': 'invalid'}),
        throwsFormatException);
    expect(() => QuestionModel.fromJson({...question(), 'id': ''}),
        throwsFormatException);
  });
  test('arrange decodes arrays while preserving multiword chips', () {
    final model = QuestionModel.fromJson({
      ...question('arrange'),
      'options': '["school","go to","I","home"]',
      'correct_answer': '["I","go to","school"]',
    });
    expect(model.correctAnswer, ['I', 'go to', 'school']);
    expect(model.options, ['school', 'go to', 'I', 'home']);
  });
  test('malformed options are not silently accepted', () {
    expect(() => QuestionModel.fromJson({...question(), 'options': '[broken'}),
        throwsFormatException);
    expect(
        () => QuestionModel.fromJson({
              ...question(),
              'options': [1, 2]
            }),
        throwsFormatException);
  });
  test('typing preserves numeric text and explanation', () {
    final model = QuestionModel.fromJson({
      ...question('typing'),
      'correct_answer': '0',
      'options': null,
      'explanation': 'Giải thích',
    });
    expect(model.correctAnswer, '0');
    expect(model.options, isNull);
    expect(model.explanation, 'Giải thích');
  });
  test('listening reads the spoken text, choices and answer as strings', () {
    final model = QuestionModel.fromJson({
      ...question('listening'),
      'question_text': 'Good morning',
      'correct_answer': 'Chào buổi sáng',
      'options': '["Chào buổi sáng","Chúc ngủ ngon"]',
    });
    expect(model.type, QuestionType.listening);
    expect(model.questionText, 'Good morning');
    expect(model.correctAnswer, 'Chào buổi sáng');
    expect(model.options, ['Chào buổi sáng', 'Chúc ngủ ngon']);
  });
  for (final type in ['multipleChoice', 'listening', 'arrange']) {
    test('$type rejects missing or single options', () {
      final payload = question(type);
      if (type == 'arrange') {
        payload['correct_answer'] = ['Xin chào', 'Tạm biệt'];
      }
      expect(() => QuestionModel.fromJson({...payload, 'options': null}),
          throwsFormatException);
      expect(
          () => QuestionModel.fromJson({
                ...payload,
                'options': ['Xin chào']
              }),
          throwsFormatException);
    });
  }
  test('typing rejects an array or empty answer', () {
    expect(
        () => QuestionModel.fromJson(
            {...question('typing'), 'correct_answer': ''}),
        throwsFormatException);
    expect(
        () => QuestionModel.fromJson({
              ...question('typing'),
              'correct_answer': ['Hello']
            }),
        throwsFormatException);
  });
  test('public anti-cheat payload omits correct_answer cleanly', () {
    final mc = QuestionModel.fromJson({
      'id': 'q1_A1_01',
      'unit_id': 1,
      'cefr_level': 'A1',
      'type': 'multipleChoice',
      'question_text': 'Chọn nghĩa của Hello',
      'options': ['Xin chào', 'Tạm biệt'],
    });
    expect(mc.correctAnswer, isNull);
    expect(mc.options, ['Xin chào', 'Tạm biệt']);

    final arr = QuestionModel.fromJson({
      'id': 'q1_A1_09',
      'unit_id': 1,
      'cefr_level': 'A1',
      'type': 'arrange',
      'question_text': 'Sắp xếp câu',
      'options': ['Good', 'morning'],
    });
    expect(arr.correctAnswer, isNull);
    expect(arr.options, ['Good', 'morning']);
  });
  for (final value in ['', 'essay', 'true_false', 'fill_blank', null]) {
    test('unsupported type $value never falls back to multipleChoice', () {
      expect(() => QuestionModel.fromJson({...question(), 'type': value}),
          throwsFormatException);
    });
  }
}
