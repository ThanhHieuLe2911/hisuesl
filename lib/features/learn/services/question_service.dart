import '../../../core/models/cefr_level.dart';
import '../models/question_model.dart';
import 'api_service.dart';

class QuestionService {
  Future<List<QuestionModel>> getQuestionsByUnit(int unitId,
      {required String level}) async {
    level = CefrLevel.require(level);
    final result =
        await ApiService.get('questions?unit_id=$unitId&level=$level');
    if (result['success'] != true || result['isList'] != true) {
      throw Exception('Không tải được câu hỏi: ${result['error']}');
    }
    final questions = (result['data'] as List)
        .map((q) => QuestionModel.fromJson(q as Map<String, dynamic>))
        .toList();
    if (questions.any((q) => q.cefrLevel != level || q.unitId != unitId)) {
      throw const FormatException('Câu hỏi trả về sai chủ đề hoặc trình độ.');
    }
    return questions;
  }
}
