import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/features/speaking/services/speech_service.dart';
import 'package:hisuesl/widgets/ipa_text.dart';
import '../models/srs_item.dart';
import '../services/srs_service.dart';
import 'srs_review_screen.dart';

/// Màn hình Danh sách câu sai (Tổng quan trước khi bắt đầu ôn):
/// - Hiển thị rõ ràng học viên đang có những câu sai nào (Chủ đề, Cấp độ, Dạng bài, Trạng thái lịch ôn).
/// - Cho phép bật/tắt câu phát âm (Micro) trước khi bắt đầu để không bị bỏ qua giữa chừng.
/// - Nút bắt đầu ghi rõ chính xác số câu của phiên ôn sắp làm.
class SrsOverviewScreen extends StatefulWidget {
  final bool forHeartRecovery;
  final SrsService? srsService;
  final SpeechRecognizerAdapter? speechRecognizer;

  const SrsOverviewScreen({
    super.key,
    this.forHeartRecovery = false,
    this.srsService,
    this.speechRecognizer,
  });

  @override
  State<SrsOverviewScreen> createState() => _SrsOverviewScreenState();
}

class _SrsOverviewScreenState extends State<SrsOverviewScreen> {
  late final SrsService _srsService = widget.srsService ?? SrsService();

  bool _isLoading = true;
  String? _loadError;
  SrsSummary _summary = SrsSummary.empty;
  List<SrsItem> _items = [];
  bool _includeSpeaking = true;
  bool _heartRecoveredAny = false;

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  Future<void> _loadOverview() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final res = await _srsService.fetchQueue(
        limit: 30,
        includeUpcoming: true,
      );
      if (!mounted) return;
      setState(() {
        _summary = res.summary;
        _items = res.items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _startSession({
    required bool startDueMode,
    required int sessionCount,
  }) async {
    final recovered = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SrsReviewScreen(
          includeUpcoming: !startDueMode,
          forHeartRecovery:
              widget.forHeartRecovery && _summary.canRecoverHeart,
          excludeSpeaking: !_includeSpeaking,
          sessionLimit: sessionCount,
          srsService: _srsService,
          speechRecognizer: widget.speechRecognizer,
        ),
      ),
    );
    if (recovered == true) {
      _heartRecoveredAny = true;
    }
    if (mounted) {
      await _loadOverview();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hasSpeakingInList = _items.any((e) => e.isSpeaking);
    final List<SrsItem> filteredItems = _includeSpeaking
        ? _items
        : _items.where((e) => !e.isSpeaking).toList();
    final List<SrsItem> filteredDue =
        filteredItems.where((e) => e.isDue).toList();

    final bool startDueMode = filteredDue.isNotEmpty;
    final int sessionCount = startDueMode
        ? math.min(10, filteredDue.length)
        : math.min(5, filteredItems.length);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_heartRecoveredAny);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded,
                color: AppColors.textMain),
            onPressed: () => Navigator.of(context).pop(_heartRecoveredAny),
          ),
          title: Text(
            'Ôn lại câu sai',
            style: GoogleFonts.dongle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: AppColors.textMain,
            ),
          ),
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
            : _loadError != null
                ? _buildErrorBody()
                : _items.isEmpty
                    ? _buildEmptyBody()
                    : Column(
                        children: [
                          Expanded(
                            child: ListView(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 14, 16, 16),
                              children: [
                                _buildSummaryHeader(),
                                if (hasSpeakingInList) ...[
                                  const SizedBox(height: 12),
                                  _buildSpeakingToggle(),
                                ],
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Danh sách câu cần ghi nhớ (${filteredItems.length})',
                                        style: GoogleFonts.dongle(
                                          fontSize: 25,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.textMain,
                                          height: 1.0,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (filteredItems.isEmpty)
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.shade50,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                          color: Colors.orange.shade200),
                                    ),
                                    child: Text(
                                      'Các câu sai còn lại đều là câu phát âm. Hãy bật lại mục "Bao gồm câu phát âm" ở trên để luyện tập.',
                                      style: GoogleFonts.dongle(
                                        fontSize: 22,
                                        color: Colors.orange.shade900,
                                        height: 1.15,
                                      ),
                                    ),
                                  )
                                else
                                  ...filteredItems
                                      .map((item) => _buildMistakeCard(item)),
                              ],
                            ),
                          ),
                          _buildBottomActionBar(
                            startDueMode: startDueMode,
                            sessionCount: sessionCount,
                            canStart: filteredItems.isNotEmpty,
                          ),
                        ],
                      ),
      ),
    );
  }

  Widget _buildSummaryHeader() {
    final bool hasDue = _summary.dueCount > 0;
    final Color accent = hasDue ? Colors.indigo : Colors.teal;
    final Color bg = hasDue ? Colors.indigo.shade50 : Colors.teal.shade50;
    final Color border =
        hasDue ? Colors.indigo.shade200 : Colors.teal.shade200;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasDue
                    ? Icons.assignment_late_rounded
                    : Icons.check_circle_rounded,
                color: accent,
                size: 26,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasDue
                      ? 'Hôm nay cần ôn: ${_summary.dueCount} câu'
                      : 'Đã xong lượt ôn hôm nay!',
                  style: GoogleFonts.dongle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: accent,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            hasDue
                ? 'Đang theo dõi ${_summary.activeCount} câu'
                    '${_summary.masteredCount > 0 ? ' • Đã nhớ vững ${_summary.masteredCount} câu' : ''}'
                : 'Còn ${_summary.upcomingCount} câu chờ nhắc lại sau ${_summary.daysUntilNextDue()} ngày'
                    '${_summary.masteredCount > 0 ? ' • Đã nhớ vững ${_summary.masteredCount} câu' : ''}',
            style: GoogleFonts.dongle(
              fontSize: 21,
              color: Colors.grey.shade800,
              height: 1.15,
            ),
          ),
          if (widget.forHeartRecovery && _summary.canRecoverHeart) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.pink.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.pink.shade200),
              ),
              child: Text(
                'Đạt từ 70% trở lên để nhận +1 tim miễn phí ♥',
                style: GoogleFonts.dongle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.pink.shade700,
                  height: 1.05,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSpeakingToggle() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: SwitchListTile(
        dense: true,
        activeThumbColor: Colors.indigo,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        title: Text(
          'Bao gồm câu phát âm (Micro)',
          style: GoogleFonts.dongle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
            color: AppColors.textMain,
            height: 1.0,
          ),
        ),
        subtitle: Text(
          'Tắt đi nếu bạn đang ở nơi không tiện nói',
          style: GoogleFonts.dongle(
            fontSize: 19,
            color: Colors.grey.shade600,
            height: 1.05,
          ),
        ),
        value: _includeSpeaking,
        onChanged: (val) => setState(() => _includeSpeaking = val),
      ),
    );
  }

  Widget _buildMistakeCard(SrsItem item) {
    final bool isDue = item.isDue;
    final String statusText =
        isDue ? 'Cần ôn hôm nay' : 'Nhắc sau ${item.daysUntilReview()} ngày';
    final Color statusBg =
        isDue ? Colors.orange.shade50 : Colors.grey.shade100;
    final Color statusFg =
        isDue ? Colors.orange.shade900 : Colors.grey.shade700;

    final String previewText = item.isSpeaking
        ? (item.speakingChallenge?.isSentence == true
            ? 'Đọc câu: ${item.speakingChallenge!.targetText}'
            : 'Đọc từ: ${item.speakingChallenge?.targetText ?? item.question.questionText}')
        : item.question.questionText;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Chủ đề: ${item.unitTitle}, Cấp độ: ${item.cefrLevel}',
                  style: GoogleFonts.dongle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: Colors.indigo.shade700,
                    height: 1.05,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  statusText,
                  style: GoogleFonts.dongle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: statusFg,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: item.isSpeaking
                      ? Colors.purple.shade50
                      : Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  item.typeLabel,
                  style: GoogleFonts.dongle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: item.isSpeaking
                        ? Colors.purple.shade700
                        : Colors.blue.shade700,
                    height: 1.0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IpaText.rich(
                  previewText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  baseStyle: GoogleFonts.dongle(
                    fontSize: 22,
                    color: Colors.black87,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionBar({
    required bool startDueMode,
    required int sessionCount,
    required bool canStart,
  }) {
    final Color btnColor = startDueMode ? Colors.indigo : Colors.teal;
    final String btnLabel = startDueMode
        ? 'ÔN $sessionCount CÂU HÔM NAY'
        : 'LUYỆN TẬP $sessionCount CÂU';
    final String caption = startDueMode
        ? 'Không mất tim • Đạt từ 70% trở lên để vượt qua'
        : 'Luyện thêm tự do • Không mất tim • Giữ nguyên lịch nhắc';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: btnColor,
                    disabledBackgroundColor: Colors.grey.shade300,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: canStart ? 2 : 0,
                  ),
                  onPressed: canStart
                      ? () => _startSession(
                            startDueMode: startDueMode,
                            sessionCount: sessionCount,
                          )
                      : null,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      canStart ? btnLabel : 'CHƯA CÓ CÂU PHÙ HỢP',
                      style: GoogleFonts.dongle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: canStart ? Colors.white : Colors.grey.shade600,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                caption,
                textAlign: TextAlign.center,
                style: GoogleFonts.dongle(
                  fontSize: 19,
                  color: Colors.grey.shade600,
                  height: 1.05,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyBody() {
    final bool allMastered = _summary.masteredCount > 0;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              allMastered
                  ? Icons.emoji_events_rounded
                  : Icons.auto_awesome_rounded,
              size: 76,
              color: allMastered ? Colors.amber : AppColors.primary,
            ),
            const SizedBox(height: 14),
            Text(
              allMastered
                  ? 'Bạn đã nhớ vững toàn bộ câu sai!'
                  : 'Chưa có câu sai nào!',
              textAlign: TextAlign.center,
              style: GoogleFonts.dongle(
                fontSize: 34,
                fontWeight: FontWeight.bold,
                color: AppColors.textMain,
                height: 1.0,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              allMastered
                  ? 'Tuyệt vời! Bạn đã ôn chắc tất cả ${_summary.masteredCount} câu từng nhầm trước đây.'
                  : 'Khi làm sai trong bài kiểm tra, câu hỏi sẽ tự động lưu tại đây để bạn ôn lại.',
              textAlign: TextAlign.center,
              style: GoogleFonts.dongle(
                fontSize: 23,
                color: Colors.grey.shade600,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBody() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 60, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              _loadError!,
              textAlign: TextAlign.center,
              style: GoogleFonts.dongle(
                fontSize: 24,
                color: Colors.grey.shade700,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: const StadiumBorder(),
              ),
              onPressed: _loadOverview,
              child: Text(
                'THỬ LẠI',
                style: GoogleFonts.dongle(
                  fontSize: 26,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
