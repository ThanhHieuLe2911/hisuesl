import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/models/cefr_level.dart';
import '../../../widgets/server_config_dialog.dart';
import '../../auth/screens/onboarding_screen.dart';
import '../models/topic_model.dart';
import '../models/unit_progress.dart';
import '../services/api_service.dart';
import '../services/progress_service.dart';
import '../services/topic_service.dart';

typedef LevelTopicsBuilder = Widget Function(BuildContext context, String level,
    List<TopicModel> topics, Map<int, UnitProgress> progress);

/// A profile change replaces the keyed loader, so stale level data is never shown.
class LevelTopicsView extends StatefulWidget {
  const LevelTopicsView(
      {super.key,
      required this.builder,
      this.withVocabulary = true,
      this.firestore,
      this.auth,
      this.topicService});
  final LevelTopicsBuilder builder;
  final bool withVocabulary;
  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final TopicService? topicService;
  @override
  State<LevelTopicsView> createState() => _LevelTopicsViewState();
}

class _LevelTopicsViewState extends State<LevelTopicsView> {
  late final _db = widget.firestore ?? FirebaseFirestore.instance;
  late final _user = (widget.auth ?? FirebaseAuth.instance).currentUser;
  late final _profile = _user == null
      ? null
      : _db.collection('users').doc(_user!.uid).snapshots();

  @override
  Widget build(BuildContext context) {
    if (_user == null) return const Center(child: Text('Vui lòng đăng nhập.'));
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _profile,
      builder: (context, snapshot) {
        if (snapshot.hasError)
          return const Center(
              child: Text(
                  'Không đọc được hồ sơ học tập. Hãy kiểm tra kết nối và quyền Firestore.'));
        if (!snapshot.hasData)
          return const Center(child: CircularProgressIndicator());
        final profileLevel = CefrLevel.parse(snapshot.data!.data()?['level']);
        if (profileLevel == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Vui lòng cập nhật trình độ trong hồ sơ để học tiếp.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const OnboardingScreen(),
                        ),
                      );
                    },
                    child: const Text('Chọn trình độ ngay'),
                  ),
                ],
              ),
            ),
          );
        }
        return _LevelContent(
          key: ValueKey('${_user!.uid}:$profileLevel'),
          level: profileLevel,
          withVocabulary: widget.withVocabulary,
          builder: widget.builder,
          progressService:
              ProgressService(firestore: _db, userId: () => _user!.uid),
          topicService: widget.topicService ?? TopicService(),
          allowAutoDiscoverOnRetry: widget.topicService == null,
        );
      },
    );
  }
}

class _LevelContent extends StatefulWidget {
  const _LevelContent(
      {super.key,
      required this.level,
      required this.builder,
      required this.progressService,
      required this.topicService,
      required this.withVocabulary,
      this.allowAutoDiscoverOnRetry = true});
  final String level;
  final bool withVocabulary;
  final bool allowAutoDiscoverOnRetry;
  final LevelTopicsBuilder builder;
  final ProgressService progressService;
  final TopicService topicService;
  @override
  State<_LevelContent> createState() => _LevelContentState();
}

class _LevelContentState extends State<_LevelContent> {
  late Future<List<TopicModel>> _topics = _load();
  late final _progress = widget.progressService.watch(widget.level);
  Future<List<TopicModel>> _load() => widget.topicService
      .getTopics(level: widget.level, withVocabulary: widget.withVocabulary);

  Future<List<TopicModel>> _retryWithAutoDiscover() async {
    if (widget.allowAutoDiscoverOnRetry && !ApiService.isProductionConfigured) {
      await ApiService.discoverLocalBackend();
    }
    return _load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<TopicModel>>(
        future: _topics,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final showServerConfig =
                kDebugMode || !ApiService.isProductionConfigured;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _topics = _retryWithAutoDiscover();
                        });
                      },
                      child: const Text(
                        'Không tải được học liệu. Nhấn để thử lại.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (showServerConfig) ...[
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final changed =
                              await ServerConfigDialog.show(context);
                          if (changed == true && mounted) {
                            setState(() {
                              _topics = _load();
                            });
                          }
                        },
                        icon: const Icon(Icons.dns_rounded, size: 18),
                        label: const Text('Cấu hình máy chủ'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }
          if (snapshot.data!.isEmpty) {
            return const Center(child: Text('Chưa có chủ đề phù hợp.'));
          }
          return StreamBuilder<Map<int, UnitProgress>>(
            stream: _progress,
            builder: (context, progress) {
              if (progress.hasError)
                return const Center(
                    child: Text(
                        'Không đọc được tiến độ. Hãy kiểm tra kết nối và quyền Firestore.'));
              if (!progress.hasData)
                return const Center(child: CircularProgressIndicator());
              return widget.builder(
                  context, widget.level, snapshot.data!, progress.data!);
            },
          );
        },
      );
}
