import '../../../core/models/cefr_level.dart';
import 'package:flutter/material.dart';
import 'vocab_model.dart';

class TopicModel {
  final String? cefrLevel;
  final int questionCount;
  final int vocabularyCount;
  final int id;
  final String title;
  final String description;
  final String imagePath;
  final Color color;
  final List<VocabModel> vocabularies;
  bool isLearned;

  TopicModel({
    this.cefrLevel,
    this.questionCount = 0,
    this.vocabularyCount = 0,
    required this.id,
    required this.title,
    required this.description,
    required this.imagePath,
    required this.color,
    required this.vocabularies,
    this.isLearned = false,
  });

  factory TopicModel.fromJson(
      Map<String, dynamic> json, List<VocabModel> vocabs) {
    return TopicModel(
      cefrLevel: json['cefr_level'] == null
          ? null
          : CefrLevel.require(json['cefr_level']),
      questionCount: int.tryParse('${json['question_count']}') ?? 0,
      vocabularyCount:
          int.tryParse('${json['vocabulary_count']}') ?? vocabs.length,
      id: int.parse(json['id'].toString()),
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      imagePath: json['image_path'] as String? ?? 'assets/icons/default.png',
      color: _parseColor(json['color'] as String?),
      vocabularies: vocabs,
      isLearned: false,
    );
  }

  static Color _parseColor(String? hex) {
    if (hex == null || hex.isEmpty) return const Color(0xFF4CB050);
    final cleanHex = hex.replaceFirst('#', '');
    return Color(int.parse('FF$cleanHex', radix: 16));
  }
}
