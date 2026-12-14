import '../../../core/models/cefr_level.dart';
import '../models/topic_model.dart';
import '../models/vocab_model.dart';
import 'api_service.dart';

class _CacheEntry<T> {
  final T value;
  final DateTime expiresAt;
  const _CacheEntry(this.value, this.expiresAt);
  bool get isValid => DateTime.now().isBefore(expiresAt);
}

class TopicService {
  static const Duration _cacheTtl = Duration(minutes: 3);
  static final Map<String, _CacheEntry<List<TopicModel>>> _topicsCache = {};
  static final Map<String, _CacheEntry<List<VocabModel>>> _vocabCache = {};

  static void clearCache() {
    _topicsCache.clear();
    _vocabCache.clear();
  }

  Future<List<VocabModel>> _getVocabs(int id, String? level) async {
    final cacheKey = '${ApiService.baseUrl}|$id|${level ?? "ALL"}';
    final cached = _vocabCache[cacheKey];
    if (cached != null && cached.isValid) {
      return List<VocabModel>.from(cached.value);
    }

    final result = await ApiService.get(
        'vocabularies?unit_id=$id${level == null ? "" : "&level=$level"}');
    if (result['success'] != true || result['isList'] != true) {
      throw Exception('Không tải được từ vựng: ${result['error']}');
    }
    final list = (result['data'] as List)
        .map((v) => VocabModel.fromJson(v as Map<String, dynamic>))
        .toList();
    if (list.isNotEmpty) {
      _vocabCache[cacheKey] =
          _CacheEntry(list, DateTime.now().add(_cacheTtl));
    }
    return list;
  }

  Future<List<TopicModel>> getTopics(
          {required String level, bool withVocabulary = true}) =>
      _topics(CefrLevel.require(level), withVocabulary);

  Future<List<TopicModel>> getAllTopics() => _topics(null, true);

  Future<List<VocabModel>> getVocabulariesByUnit(int unitId,
          {required String level}) =>
      _getVocabs(unitId, CefrLevel.require(level));

  Future<List<TopicModel>> _topics(String? level, bool withVocabulary) async {
    final cacheKey =
        '${ApiService.baseUrl}|${level ?? "ALL"}|v=$withVocabulary';
    final cached = _topicsCache[cacheKey];
    if (cached != null && cached.isValid) {
      return List<TopicModel>.from(cached.value);
    }

    final queryParts = <String>[];
    if (level != null) queryParts.add('level=$level');
    if (withVocabulary) queryParts.add('include_vocab=1');
    final query = queryParts.isEmpty ? '' : '?${queryParts.join('&')}';

    final result = await ApiService.get('topics$query');
    if (result['success'] != true || result['isList'] != true) {
      throw Exception('Không tải được chủ đề: ${result['error']}');
    }
    final expiresAt = DateTime.now().add(_cacheTtl);
    final topics = await Future.wait((result['data'] as List).map((item) async {
      final json = item as Map<String, dynamic>;
      final id = int.parse(json['id'].toString());
      if (level != null && json['cefr_level'] != level) {
        throw const FormatException('Backend chưa hỗ trợ lọc trình độ.');
      }

      List<VocabModel> vocabs;
      if (!withVocabulary) {
        vocabs = <VocabModel>[];
      } else if (json['vocabularies'] is List) {
        vocabs = (json['vocabularies'] as List)
            .map((v) => VocabModel.fromJson(v as Map<String, dynamic>))
            .toList();
      } else {
        vocabs = await _getVocabs(id, level);
      }

      if (level != null && vocabs.any((v) => v.cefrLevel != level)) {
        throw const FormatException('Từ vựng trả về sai trình độ.');
      }
      if (withVocabulary && vocabs.isNotEmpty) {
        _vocabCache['${ApiService.baseUrl}|$id|${level ?? "ALL"}'] =
            _CacheEntry(vocabs, expiresAt);
      }
      return TopicModel.fromJson(json, vocabs);
    }));

    if (topics.isNotEmpty) {
      _topicsCache[cacheKey] = _CacheEntry(topics, expiresAt);
    }
    return topics;
  }

  Future<TopicModel?> getTopicById(int id, {required String level}) async {
    level = CefrLevel.require(level);
    final result =
        await ApiService.get('topics?id=$id&level=$level&include_vocab=1');
    if (result['success'] != true || result['isList'] != false) {
      if (result['statusCode'] == 404 || result['error'] == 'HTTP 404') {
        return null;
      }
      throw Exception('Không tải được chủ đề: ${result['error']}');
    }
    final json = result['data'] as Map<String, dynamic>;
    final vocabs = json['vocabularies'] is List
        ? (json['vocabularies'] as List)
            .map((v) => VocabModel.fromJson(v as Map<String, dynamic>))
            .toList()
        : await _getVocabs(id, level);
    if (int.tryParse('${json['id']}') != id ||
        json['cefr_level'] != level ||
        vocabs.any((v) => v.cefrLevel != level)) {
      throw const FormatException('Học liệu trả về sai chủ đề hoặc trình độ.');
    }
    return TopicModel.fromJson(json, vocabs);
  }
}
