import 'package:flutter/material.dart';
import 'package:flip_card/flip_card.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import '../../../core/constants/app_colors.dart';
import '../../../widgets/ipa_text.dart';
import '../../speaking/widgets/speaking_practice_sheet.dart';
import '../models/topic_model.dart';
import '../models/vocab_model.dart';
import '../services/vocab_service.dart';

class FlashcardScreen extends StatefulWidget {
  final TopicModel topic;
  final VocabService? vocabService;
  const FlashcardScreen({super.key, required this.topic, this.vocabService});

  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen> {
  final FlutterTts _flutterTts = FlutterTts();
  // Tăng Viewport để thẻ bên cạnh lộ ra ít hơn, tập trung vào thẻ chính
  final PageController _pageController = PageController(viewportFraction: 0.9);
  late final VocabService _vocabService = widget.vocabService ?? VocabService();

  List<String> _favoriteIds = [];
  int _currentIndex = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _initTts();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _flutterTts.stop();
    super.dispose();
  }

  void _initTts() async {
    await _flutterTts.setLanguage("en-US");
    await _flutterTts.setSpeechRate(0.5);
  }

  void _speak(String text) async => await _flutterTts.speak(text);

  void _openSpeakingSheet(VocabModel vocab, {bool sentence = false}) {
    _flutterTts.stop();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SpeakingPracticeSheet(
        vocab: vocab,
        initialPracticeSentence: sentence,
      ),
    );
  }

  void _finishLesson() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _vocabService.markUnitAsLearned(
          widget.topic.id, widget.topic.cefrLevel!);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Chưa lưu được tiến độ. Hãy thử lại.')));
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (mounted) {
      showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24)),
                title: const Icon(Icons.stars_rounded,
                    color: Colors.amber, size: 70),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text("Hoàn thành!",
                        style: GoogleFonts.dongle(
                            fontSize: 45,
                            fontWeight: FontWeight.bold,
                            height: 1.0)),
                    Text("Bạn đã học hết từ vựng bài này. Bài kiểm tra đã được mở khóa!",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.dongle(
                            fontSize: 26, color: Colors.grey)),
                  ],
                ),
                actions: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: const StadiumBorder(),
                          elevation: 5,
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          Navigator.pop(context);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 30, vertical: 8),
                          child: Text("TUYỆT VỜI",
                              style: GoogleFonts.dongle(
                                  fontSize: 28, color: Colors.white)),
                        ),
                      ),
                    ),
                  )
                ],
              ));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.topic.vocabularies.isEmpty) {
      return Scaffold(
        appBar: AppBar(leading: const BackButton()),
        body: const Center(child: Text('Chủ đề này chưa có từ vựng.')),
      );
    }
    // Lấy kích thước màn hình để tính toán tỉ lệ
    final size = MediaQuery.of(context).size;
    bool isLastCard = _currentIndex == widget.topic.vocabularies.length - 1;

    return StreamBuilder<List<String>>(
        stream: _vocabService.getFavoriteVocabIds(),
        builder: (context, snapshot) {
          if (snapshot.hasData) _favoriteIds = snapshot.data!;

          return Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.close_rounded,
                    color: AppColors.textMain, size: 30),
                onPressed: () => Navigator.pop(context),
              ),
              title: LinearPercentIndicator(
                lineHeight: 10.0,
                percent: (_currentIndex + 1) / widget.topic.vocabularies.length,
                progressColor: AppColors.primary,
                backgroundColor: Colors.grey.shade200,
                barRadius: const Radius.circular(10),
                animation: true,
                animateFromLastPercent: true,
              ),
            ),
            body: Column(
              children: [
                const SizedBox(height: 10),
                Text(
                  widget.topic.title,
                  style: GoogleFonts.dongle(
                      fontSize: 28,
                      color: AppColors.textMain,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10), // Giảm khoảng cách này lại

                // --- PAGE VIEW VỚI TỈ LỆ CAO HƠN ---
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: widget.topic.vocabularies.length,
                    onPageChanged: (index) =>
                        setState(() => _currentIndex = index),
                    itemBuilder: (context, index) {
                      return AnimatedBuilder(
                        animation: _pageController,
                        builder: (context, child) {
                          double value = 1.0;
                          if (_pageController.position.haveDimensions) {
                            value = _pageController.page! - index;
                            value = (1 - (value.abs() * 0.1)).clamp(0.0, 1.0);
                          }

                          // --- TÍNH TOÁN KÍCH THƯỚC MỚI ---
                          // Chiều cao = 75% màn hình (trừ đi phần AppBar và Text)
                          // Chiều rộng = 90% màn hình
                          double cardHeight = size.height * 0.70;
                          double cardWidth = size.width * 0.90;

                          return Center(
                            child: SizedBox(
                              height:
                                  Curves.easeOut.transform(value) * cardHeight,
                              width:
                                  Curves.easeOut.transform(value) * cardWidth,
                              child: child,
                            ),
                          );
                        },
                        child: _buildFlashcardItem(
                            widget.topic.vocabularies[index]),
                      );
                    },
                  ),
                ),

                // --- NÚT HOÀN THÀNH (Nằm đè lên phần dưới hoặc đẩy lên) ---
                // Mình dùng Container chiều cao cố định để giữ chỗ, tránh nhảy layout
                SizedBox(
                  height: 80,
                  child: Center(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 300),
                      opacity: isLastCard ? 1.0 : 0.0,
                      child: isLastCard
                          ? SizedBox(
                              width: size.width *
                                  0.8, // Nút rộng bằng 80% màn hình
                              height: 56,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16)),
                                  elevation: 8,
                                ),
                                onPressed: _finishLesson,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text("HOÀN THÀNH BÀI HỌC",
                                      maxLines: 1,
                                      style: GoogleFonts.dongle(
                                          fontSize: 32,
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold)),
                                ),
                              ),
                            )
                          : Text(
                              "${_currentIndex + 1}/${widget.topic.vocabularies.length}",
                              style: GoogleFonts.dongle(
                                  fontSize: 24, color: Colors.grey.shade400),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
            ),
          );
        });
  }

  Widget _buildFlashcardItem(VocabModel vocab) {
    final bool isFav = _favoriteIds.contains(vocab.id);
    return FlipCard(
      direction: FlipDirection.HORIZONTAL,
      speed: 400,
      front: _buildCardFace(vocab, isFront: true, isFav: isFav),
      back: _buildCardFace(vocab, isFront: false, isFav: isFav),
    );
  }

  Widget _buildVocabWordWidget(String rawWord) {
    final word = rawWord.trim();
    final isSingleWord = !word.contains(RegExp(r'\s+'));
    if (isSingleWord) {
      // Từ đơn (như "Appointment", "Responsibility"): luôn giữ trên 1 dòng, tự co cỡ chữ nếu dài
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          word,
          maxLines: 1,
          textAlign: TextAlign.center,
          style: GoogleFonts.dongle(
            fontSize: 64,
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
            height: 1.0,
          ),
        ),
      );
    }

    // Cụm nhiều từ: tự hạ cỡ chữ theo độ dài để xuống dòng gọn gàng theo ranh giới từ
    final double fontSize = word.length <= 14
        ? 54
        : (word.length <= 22 ? 44 : 36);
    return Text(
      word,
      textAlign: TextAlign.center,
      style: GoogleFonts.dongle(
        fontSize: fontSize,
        color: AppColors.primary,
        fontWeight: FontWeight.bold,
        height: 1.05,
      ),
    );
  }

  Widget _buildCardFace(VocabModel vocab,
      {required bool isFront, required bool isFav}) {
    final meaningLen = vocab.meaning.trim().length;
    final double meaningSize = meaningLen <= 14
        ? 50
        : (meaningLen <= 28 ? 40 : 32);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            offset: const Offset(0, 10),
            blurRadius: 20,
          ),
        ],
        border: Border.all(color: Colors.grey.shade100, width: 2),
      ),
      child: Column(
        children: [
          // Vùng trên dành riêng cho nút Yêu thích (không bao giờ đè lên chữ từ vựng)
          Align(
            alignment: Alignment.topRight,
            child: IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              icon: Icon(
                  isFav ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: isFav ? Colors.amber : Colors.grey.shade300,
                  size: 38),
              onPressed: () => _vocabService.toggleFavorite(vocab.id),
            ),
          ),

          // Vùng nội dung chính nằm giữa — tự cuộn nhẹ nếu nội dung quá dài, không bao giờ overflow
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isFront) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _buildVocabWordWidget(vocab.word),
                      ),
                      const SizedBox(height: 10),
                      if (vocab.pronunciation.trim().isNotEmpty)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(12)),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: IpaText.pure(
                              vocab.pronunciation,
                              fontSize: 18,
                              color: Colors.blueGrey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      const SizedBox(height: 22),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: _buildCardActionButton(
                              icon: Icons.volume_up_rounded,
                              label: 'Nghe mẫu',
                              color: AppColors.primary,
                              onTap: () => _speak(vocab.word),
                            ),
                          ),
                          const SizedBox(width: 24),
                          Flexible(
                            child: _buildCardActionButton(
                              icon: Icons.mic_rounded,
                              label: 'Tập đọc',
                              color: Colors.teal,
                              onTap: () => _openSpeakingSheet(vocab),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(vocab.meaning,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.dongle(
                                fontSize: meaningSize,
                                color: AppColors.textMain,
                                fontWeight: FontWeight.bold,
                                height: 1.05)),
                      ),
                      const SizedBox(height: 10),
                      Text(vocab.type.toUpperCase(),
                          style: GoogleFonts.dongle(
                              fontSize: 25,
                              color: Colors.orange,
                              fontWeight: FontWeight.bold,
                              height: 1.0)),
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text("Ex: ${vocab.exampleSentence}",
                            textAlign: TextAlign.center,
                            style: GoogleFonts.dongle(
                                fontSize: 28,
                                color: Colors.grey.shade600,
                                height: 1.15)),
                      ),
                      if (vocab.exampleSentence.trim().isNotEmpty) ...[
                        const SizedBox(height: 16),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.teal.shade700,
                              side: BorderSide(color: Colors.teal.shade200),
                              backgroundColor: Colors.teal.shade50,
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 6),
                            ),
                            onPressed: () =>
                                _openSpeakingSheet(vocab, sentence: true),
                            icon: const Icon(Icons.mic_rounded, size: 20),
                            label: Text(
                              'Tập đọc câu ví dụ',
                              style: GoogleFonts.dongle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Vùng dưới cố định cho gợi ý lật thẻ (không bao giờ đè lên nút Nghe mẫu / Tập đọc)
          if (isFront)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.touch_app_rounded,
                      color: Colors.grey.shade300, size: 18),
                  const SizedBox(width: 6),
                  Text("Chạm để lật",
                      style: GoogleFonts.dongle(
                          fontSize: 22,
                          color: Colors.grey.shade400,
                          height: 1.0)),
                ],
              ),
            )
          else
            const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildCardActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: color, size: 38),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: GoogleFonts.dongle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: color,
                height: 1.0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
