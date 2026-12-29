import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/constants/app_colors.dart';
import '../models/topic_model.dart';
import '../services/level_progression_service.dart';
import '../services/topic_service.dart';
import '../widgets/level_topics_view.dart';
import 'flashcard_screen.dart';
import 'favorites_screen.dart';

class LearnScreen extends StatefulWidget {
  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final TopicService? topicService;

  const LearnScreen({
    super.key,
    this.firestore,
    this.auth,
    this.topicService,
  });

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        title: Padding(
          padding: const EdgeInsets.only(left: 8.0),
          child: Text(
            "Chủ đề từ vựng",
            style: GoogleFonts.dongle(
              fontSize: 38,
              color: AppColors.textMain,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: Colors.grey.shade200,
                      offset: const Offset(0, 2),
                      blurRadius: 0)
                ]),
            child: IconButton(
              icon:
                  const Icon(Icons.star_rounded, color: Colors.amber, size: 28),
              onPressed: () {
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const FavoritesScreen()));
              },
            ),
          )
        ],
      ),
      body: LevelTopicsView(
        firestore: widget.firestore,
        auth: widget.auth,
        topicService: widget.topicService,
        builder: (context, level, topics, progress) {
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.85,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
            ),
            itemCount: topics.length,
            itemBuilder: (context, index) {
              final topic = topics[index];
              final isUnlocked = LevelProgressionService.isVocabularyUnlocked(
                topics,
                index,
                progress,
              );
              final isVocabDone =
                  isUnlocked && progress[topic.id]?.vocabularyCompleted == true;
              final isQuizDone = LevelProgressionService.isUnitCompleted(
                topics,
                index,
                progress,
              );
              final prevTopic =
                  LevelProgressionService.previousTopicOf(topics, index);

              return _buildTopicCard(
                context,
                topic: topic,
                isUnlocked: isUnlocked,
                isVocabDone: isVocabDone,
                isQuizDone: isQuizDone,
                prevTopic: prevTopic,
              );
            },
          );
        },
      ),
    );
  }

  void _showLockedTopicDialog(BuildContext context, TopicModel prevTopic) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded,
                  size: 56, color: Colors.grey),
              const SizedBox(height: 12),
              Text(
                'Chưa mở khóa',
                style: GoogleFonts.dongle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Hoàn thành bài kiểm tra Unit ${prevTopic.id} - ${prevTopic.title} để mở từ vựng chủ đề này.',
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 23,
                  color: Colors.grey.shade700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    'ĐÃ HIỂU',
                    style: GoogleFonts.dongle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopicCard(
    BuildContext context, {
    required TopicModel topic,
    required bool isUnlocked,
    required bool isVocabDone,
    required bool isQuizDone,
    required TopicModel? prevTopic,
  }) {
    final Color accent = isUnlocked ? topic.color : Colors.grey.shade400;

    return GestureDetector(
      onTap: () {
        if (!isUnlocked) {
          if (prevTopic != null) {
            _showLockedTopicDialog(context, prevTopic);
          }
          return;
        }
        if (topic.vocabularies.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Chủ đề này chưa có từ vựng.')));
          return;
        }
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => FlashcardScreen(topic: topic)),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: isUnlocked ? Colors.white : Colors.grey.shade50,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: isUnlocked
                  ? topic.color.withValues(alpha: 0.2)
                  : Colors.grey.withValues(alpha: 0.14),
              offset: const Offset(0, 8),
              blurRadius: 0,
            )
          ],
          border: Border.all(
            color: isUnlocked
                ? (isQuizDone ? Colors.green.shade200 : Colors.grey.shade100)
                : Colors.grey.shade200,
            width: 2,
          ),
        ),
        child: Stack(
          children: [
            if (isQuizDone || isVocabDone)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color:
                        isQuizDone ? Colors.green.shade50 : Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isQuizDone
                          ? Colors.green.shade300
                          : Colors.blue.shade200,
                    ),
                  ),
                  child: Text(
                    isQuizDone ? 'Hoàn thành' : 'Đã học',
                    style: GoogleFonts.dongle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: isQuizDone
                          ? Colors.green.shade700
                          : Colors.blue.shade700,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      height: 76,
                      width: 76,
                      decoration: BoxDecoration(
                        color: isUnlocked
                            ? topic.color.withValues(alpha: 0.1)
                            : Colors.grey.shade200,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: isUnlocked
                            ? Image.asset(
                                topic.imagePath,
                                width: 48,
                                height: 48,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) =>
                                    Icon(Icons.menu_book_rounded,
                                        color: topic.color, size: 30),
                              )
                            : Icon(
                                Icons.lock_rounded,
                                color: Colors.grey.shade500,
                                size: 34,
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      "UNIT ${topic.id}",
                      style: GoogleFonts.dongle(
                        fontSize: 22,
                        color: accent.withValues(alpha: 0.9),
                        fontWeight: FontWeight.bold,
                        height: 1.0,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4.0),
                      child: Text(
                        topic.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.dongle(
                          fontSize: 26,
                          color: isUnlocked
                              ? AppColors.textMain
                              : Colors.grey.shade500,
                          fontWeight: FontWeight.bold,
                          height: 0.9,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isUnlocked
                          ? "${topic.vocabularies.length} từ vựng"
                          : (prevTopic != null
                              ? "Cần đạt Unit ${prevTopic.id}"
                              : "Đang khóa"),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.dongle(
                        fontSize: 19,
                        color: isUnlocked
                            ? Colors.grey.shade500
                            : Colors.grey.shade500,
                        height: 1.0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
