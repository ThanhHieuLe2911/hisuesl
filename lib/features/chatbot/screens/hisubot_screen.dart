import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/widgets/ipa_markdown.dart';
import 'package:hisuesl/widgets/ipa_text.dart';
import '../models/chat_mode.dart';
import '../models/conversation.dart';
import '../services/chat_history_service.dart';
import '../services/user_data_service.dart';
import '../widgets/conversation_list_drawer.dart';

class HisubotScreen extends StatefulWidget {
  final ChatHistoryService? chatHistoryService;
  final UserDataService? userDataService;
  final bool fetchQuotaOnInit;
  final Future<void> Function(String englishText)? onSpeakEnglish;

  const HisubotScreen({
    super.key,
    this.chatHistoryService,
    this.userDataService,
    this.fetchQuotaOnInit = true,
    this.onSpeakEnglish,
  });

  @override
  State<HisubotScreen> createState() => _HisubotScreenState();
}

class _HisubotScreenState extends State<HisubotScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  late final ChatHistoryService _chatService =
      widget.chatHistoryService ?? ChatHistoryService();
  late final UserDataService _userService =
      widget.userDataService ?? UserDataService();
  FlutterTts? _tts;

  UserData? _userData;
  List<Conversation> _conversations = [];
  String? _currentConversationId;
  ChatModeConfig _activeMode = ChatModeConfig.defaultFree;
  ChatQuotaInfo? _quota;
  ChatSpamGuardStatus? _spamGuard;
  int _banRemainingSeconds = 0;
  Timer? _banCountdownTimer;
  String? _spamWarningBannerText;

  /// Tin nhắn đã lưu trên Firestore (không bị ghi đè khi AI đang stream).
  List<ChatMessage> _messages = [];

  /// Trạng thái tạm thời trong lúc AI đang stream câu trả lời.
  bool _isStreaming = false;
  String? _pendingUserMessage;
  String _streamingBotText = '';
  bool _isLoadingHistory = false;
  bool _isInitialized = false;

  StreamSubscription<List<Conversation>>? _conversationsSubscription;
  StreamSubscription<List<ChatMessage>>? _messagesSubscription;
  StreamSubscription<String>? _aiStreamSubscription;

  @override
  void initState() {
    super.initState();
    _textController.addListener(_onInputChanged);
    _loadInitialData();
  }

  void _onInputChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadInitialData() async {
    _userData = await _userService.getUserData();
    if (!mounted) return;

    if (widget.fetchQuotaOnInit) {
      unawaited(_fetchQuota());
    }

    _conversationsSubscription =
        _chatService.getConversationsStream().listen((convs) async {
      if (!mounted) return;
      final sorted = List<Conversation>.from(convs)
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

      setState(() {
        _conversations = sorted;
      });

      if (!_isInitialized) {
        if (sorted.isNotEmpty) {
          await _selectConversation(sorted.first.id,
              isInit: true, knownConv: sorted.first);
        } else {
          await _createNewConversation(modeConfig: _activeMode);
        }
        if (mounted) {
          setState(() => _isInitialized = true);
        }
      } else if (_currentConversationId != null &&
          !sorted.any((c) => c.id == _currentConversationId)) {
        if (sorted.isNotEmpty) {
          await _selectConversation(sorted.first.id,
              isInit: true, knownConv: sorted.first);
        } else {
          await _createNewConversation(modeConfig: _activeMode);
        }
      }
    }, onError: (_) {
      if (mounted && !_isInitialized) {
        setState(() => _isInitialized = true);
      }
    });
  }

  Future<void> _fetchQuota() async {
    try {
      final res = await ApiService.get('chat/quota', auth: true);
      if (!mounted) return;
      if (res['success'] == true && res['data'] is Map<String, dynamic>) {
        final parsed =
            ChatQuotaInfo.fromJson(res['data'] as Map<String, dynamic>);
        setState(() {
          _quota = parsed;
        });
        _applySpamGuard(parsed.spamGuard);
      }
    } catch (_) {}
  }

  void _applySpamGuard(ChatSpamGuardStatus? guard) {
    _banCountdownTimer?.cancel();
    _banCountdownTimer = null;

    if (!mounted) return;
    if (guard == null) return;

    final int rem = guard.isBanned ? guard.remainingSeconds : 0;
    setState(() {
      _spamGuard = guard;
      _banRemainingSeconds = rem;
      if (rem > 0) {
        _spamWarningBannerText = null;
      }
    });

    if (rem > 0) {
      _banCountdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_banRemainingSeconds <= 1) {
          timer.cancel();
          _banCountdownTimer = null;
          setState(() {
            _banRemainingSeconds = 0;
          });
          unawaited(_fetchQuota());
        } else {
          setState(() {
            _banRemainingSeconds -= 1;
          });
        }
      });
    }
  }

  Future<void> _speakEnglish(String text) async {
    if (widget.onSpeakEnglish != null) {
      await widget.onSpeakEnglish!(text);
      return;
    }
    try {
      final tts = _tts ??= FlutterTts();
      await tts.stop();
      await tts.setLanguage('en-US');
      await tts.setSpeechRate(0.47);
      await tts.speak(text);
    } catch (_) {}
  }

  ChatMessage _buildGreetingMessage() {
    final userName = _userData?.name ?? 'bạn';
    final levelText = _userData?.levelTag ?? 'A1';
    return ChatMessage(
      text: _activeMode.buildGreeting(
        userName: userName,
        levelTag: levelText,
      ),
      isUser: false,
    );
  }

  Future<void> _createNewConversation({ChatModeConfig? modeConfig}) async {
    await _cancelActiveStream();
    final targetMode = modeConfig ?? _activeMode;
    try {
      String? defaultTitle;
      if (targetMode.mode == HisubotMode.roleplay) {
        defaultTitle = 'Đóng vai: ${targetMode.topic.title}';
      } else if (targetMode.mode == HisubotMode.writing) {
        defaultTitle = 'Sửa bài viết mới';
      }
      final newConv = await _chatService.createConversation(
        mode: targetMode.storageKey,
        title: defaultTitle,
      );
      if (!mounted) return;
      await _selectConversation(newConv.id, isInit: true, knownConv: newConv);
    } catch (_) {}
  }

  Future<void> _switchMode(ChatModeConfig nextConfig) async {
    if (_isStreaming || nextConfig == _activeMode) return;

    final convId = _currentConversationId;
    if (convId != null && _messages.isEmpty) {
      // Cuộc trò chuyện hiện tại chưa có tin nhắn -> đổi chế độ ngay tại chỗ
      setState(() => _activeMode = nextConfig);
      await _chatService.updateConversationMode(convId, nextConfig.storageKey);
      if (nextConfig.mode == HisubotMode.roleplay) {
        unawaited(_chatService.renameConversation(
            convId, 'Đóng vai: ${nextConfig.topic.title}'));
      } else if (nextConfig.mode == HisubotMode.writing) {
        unawaited(_chatService.renameConversation(convId, 'Sửa bài viết'));
      }
    } else {
      // Đã có lịch sử -> tạo cuộc trò chuyện mới để tránh lẫn ngữ cảnh cũ
      setState(() => _activeMode = nextConfig);
      await _createNewConversation(modeConfig: nextConfig);
    }
  }

  Future<void> _selectConversation(
    String conversationId, {
    bool isInit = false,
    Conversation? knownConv,
  }) async {
    if (conversationId == _currentConversationId && !isInit) return;

    await _cancelActiveStream();
    await _messagesSubscription?.cancel();

    final matched = knownConv ??
        _conversations.where((c) => c.id == conversationId).firstOrNull;
    final restoredMode = matched?.modeConfig ?? _activeMode;

    if (!mounted) return;
    setState(() {
      _currentConversationId = conversationId;
      _activeMode = restoredMode;
      _messages = [];
      _isLoadingHistory = true;
    });

    _messagesSubscription =
        _chatService.loadMessages(conversationId).listen((msgs) {
      if (!mounted) return;
      setState(() {
        _messages = msgs;
        _isLoadingHistory = false;
      });
      _scrollToBottom();
    }, onError: (_) {
      if (mounted) {
        setState(() => _isLoadingHistory = false);
      }
    });
  }

  Future<void> _deleteConversation(String conversationId) async {
    if (conversationId == _currentConversationId) {
      await _cancelActiveStream();
    }
    await _chatService.deleteConversation(conversationId);
  }

  Future<void> _renameConversation(
      String conversationId, String newTitle) async {
    await _chatService.renameConversation(conversationId, newTitle);
  }

  Future<void> _cancelActiveStream({bool persistPartial = false}) async {
    final partialText = _streamingBotText.trim();
    final convId = _currentConversationId;
    await _aiStreamSubscription?.cancel();
    _aiStreamSubscription = null;
    if (mounted &&
        (_isStreaming ||
            _streamingBotText.isNotEmpty ||
            _pendingUserMessage != null)) {
      setState(() {
        _isStreaming = false;
        _streamingBotText = '';
        _pendingUserMessage = null;
      });
    }
    if (persistPartial && partialText.isNotEmpty && convId != null) {
      await _chatService.saveMessage(convId, partialText, false);
    }
  }

  Future<void> _sendMessage([String? presetText]) async {
    final text = (presetText ?? _textController.text).trim();
    final convId = _currentConversationId;
    if (text.isEmpty ||
        !_isInitialized ||
        convId == null ||
        _isStreaming ||
        _banRemainingSeconds > 0) {
      return;
    }

    final int maxChars = _activeMode.maxChars;
    if (text.length > maxChars) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nội dung tối đa $maxChars ký tự ở chế độ ${_activeMode.tabLabel}.',
          ),
        ),
      );
      return;
    }

    final int historyLimit =
        _activeMode.mode == HisubotMode.writing ? 8 : 12;
    final recent = _messages.length > historyLimit
        ? _messages.sublist(_messages.length - historyLimit)
        : _messages;
    final historyPayload = recent
        .map((m) => {
              'role': m.isUser ? 'user' : 'model',
              'text': m.text,
            })
        .toList();

    final isFirstUserMessage = _messages.isEmpty;
    final originalDraft = text;
    Future<void>? userPersistFuture;
    bool responseTruncated = false;

    if (presetText == null) {
      _textController.clear();
    }
    setState(() {
      _isStreaming = true;
      _pendingUserMessage = text;
      _streamingBotText = '';
    });
    _scrollToBottom();

    Future<void> persistUserTurnOnce() {
      return userPersistFuture ??= () async {
        await _chatService.saveMessage(convId, text, true);
        if (isFirstUserMessage && _activeMode.mode == HisubotMode.free) {
          final currentTitle = _currentConversationTitle;
          if (currentTitle.startsWith('Đoạn chat ')) {
            final preview =
                text.length > 32 ? '${text.substring(0, 32)}...' : text;
            unawaited(_chatService.renameConversation(convId, preview));
          }
        }
        if (mounted) {
          setState(() => _pendingUserMessage = null);
        }
      }();
    }

    final stream = ApiService.postSseStream(
      'chat',
      {
        'message': text,
        'history': historyPayload,
        'mode': _activeMode.storageKey,
        'topic_id': _activeMode.topicId,
        'cefr_level': _userData?.levelTag,
        'learned_units': _userData?.learnedUnits ?? const [],
        'stream': true,
      },
      auth: true,
      onDoneEvent: (event) {
        if (event['truncated'] == true) {
          responseTruncated = true;
        }
        if (!mounted) return;
        final rawQuota = event['quota'];
        if (rawQuota is Map<String, dynamic>) {
          final parsed = ChatQuotaInfo.fromJson(rawQuota);
          setState(() {
            _quota = parsed;
            _spamWarningBannerText = null;
          });
          _applySpamGuard(parsed.spamGuard);
        }
      },
    );

    _aiStreamSubscription = stream.listen(
      (chunk) {
        if (!mounted) return;
        if (userPersistFuture == null) {
          unawaited(persistUserTurnOnce());
        }
        setState(() {
          _streamingBotText += chunk;
        });
        _scrollToBottom();
      },
      onError: (e) {
        if (!mounted) return;
        final errText = e.toString().replaceFirst('Exception: ', '');
        final partialText = _streamingBotText.trim();
        final hadStreamedChunks = partialText.isNotEmpty;
        final bool isSpamBlock = e is ChatApiException &&
            (e.spamAction == 'warning' || e.spamAction == 'banned');

        setState(() {
          _isStreaming = false;
          _streamingBotText = '';
          _pendingUserMessage = null;
          if (e is ChatApiException && e.spamAction == 'warning') {
            _spamWarningBannerText = errText;
          }
        });

        if (e is ChatApiException) {
          if (e.quota != null) {
            setState(() => _quota = ChatQuotaInfo.fromJson(e.quota!));
          }
          if (e.spamGuard != null) {
            _applySpamGuard(ChatSpamGuardStatus.fromJson(e.spamGuard!));
          }
        }

        if (!hadStreamedChunks && userPersistFuture == null) {
          // Chỉ khôi phục văn bản đang gõ nếu là lỗi mạng/hệ thống bình thường, không khôi phục tin spam
          if (!isSpamBlock && _textController.text.trim().isEmpty) {
            _textController.text = originalDraft;
            _textController.selection = TextSelection.fromPosition(
              TextPosition(offset: _textController.text.length),
            );
          }
          final Color snackColor = e is ChatApiException &&
                  e.spamAction == 'banned'
              ? Colors.red.shade700
              : (e is ChatApiException && e.spamAction == 'warning'
                  ? Colors.amber.shade900
                  : Colors.orange.shade800);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errText),
              backgroundColor: snackColor,
              duration: Duration(seconds: isSpamBlock ? 5 : 4),
            ),
          );
        } else {
          // Giữ lại toàn bộ phần chữ AI đã kịp trả lời kèm ghi chú nhẹ thay vì xóa mất
          final savedPartial = hadStreamedChunks
              ? '$partialText\n\n*(Kết nối tạm gián đoạn — bạn có thể nhắn "Tiếp tục" để Hisubot viết tiếp nhé!)*'
              : 'Xin lỗi, kết nối bị gián đoạn giữa chừng.\n\n**Chi tiết:** $errText';
          unawaited(() async {
            await persistUserTurnOnce();
            await _chatService.saveMessage(convId, savedPartial, false);
          }());
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errText),
              backgroundColor: Colors.orange.shade800,
              duration: const Duration(seconds: 4),
            ),
          );
        }
        if (!isSpamBlock) {
          unawaited(_fetchQuota());
        }
        _scrollToBottom();
      },
      onDone: () async {
        final finalText = _streamingBotText.trim();
        if (finalText.isNotEmpty) {
          await persistUserTurnOnce();
        }
        if (mounted) {
          setState(() {
            _isStreaming = false;
            _streamingBotText = '';
            _pendingUserMessage = null;
          });
        }
        if (finalText.isNotEmpty) {
          final savedText = responseTruncated
              ? '$finalText\n\n*(Nội dung khá dài nên tạm dừng tại đây — bạn nhắn "Tiếp tục" để Hisubot viết nốt nhé!)*'
              : finalText;
          await _chatService.saveMessage(convId, savedText, false);
        }
        _scrollToBottom();
      },
      cancelOnError: true,
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _deleteCurrentConversation() async {
    if (_currentConversationId == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Xóa đoạn chat',
          style: GoogleFonts.dongle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Bạn có chắc muốn xóa đoạn chat hiện tại không?',
          style: GoogleFonts.dongle(fontSize: 22),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Hủy', style: GoogleFonts.dongle(fontSize: 20)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Xóa',
                style: GoogleFonts.dongle(fontSize: 20, color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true && _currentConversationId != null) {
      await _deleteConversation(_currentConversationId!);
    }
  }

  String get _currentConversationTitle {
    if (_currentConversationId == null) return 'Hisubot';
    final conv = _conversations.firstWhere(
      (c) => c.id == _currentConversationId,
      orElse: () => Conversation(
        id: '',
        title: 'Hisubot',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
    return conv.title;
  }

  List<ChatMessage> get _displayMessages {
    final list = <ChatMessage>[];
    if (_messages.isEmpty &&
        !_isLoadingHistory &&
        !_isStreaming &&
        _pendingUserMessage == null) {
      list.add(_buildGreetingMessage());
    } else {
      list.addAll(_messages);
    }
    if (_pendingUserMessage != null && _pendingUserMessage!.isNotEmpty) {
      list.add(ChatMessage(text: _pendingUserMessage!, isUser: true));
    }
    if (_isStreaming && _streamingBotText.isNotEmpty) {
      list.add(ChatMessage(text: _streamingBotText, isUser: false));
    }
    return list;
  }

  @override
  void dispose() {
    _banCountdownTimer?.cancel();
    _textController.removeListener(_onInputChanged);
    _aiStreamSubscription?.cancel();
    _messagesSubscription?.cancel();
    _conversationsSubscription?.cancel();
    _tts?.stop();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayMessages = _displayMessages;
    final isChatBanned = _banRemainingSeconds > 0;
    final canSend = _isInitialized &&
        _currentConversationId != null &&
        !_isStreaming &&
        !isChatBanned;
    final accent = _activeMode.accentColor;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF2F6F9),
      drawer: ConversationListDrawer(
        conversations: _conversations,
        currentConversationId: _currentConversationId,
        onCreateNew: () => _createNewConversation(modeConfig: _activeMode),
        onSelectConversation: _selectConversation,
        onDeleteConversation: _deleteConversation,
        onRenameConversation: _renameConversation,
      ),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon:
              const Icon(Icons.menu_rounded, color: Colors.black87, size: 24),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_activeMode.icon, color: accent, size: 26),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _currentConversationTitle,
                style: GoogleFonts.dongle(
                  color: Colors.black87,
                  fontWeight: FontWeight.bold,
                  fontSize: 28,
                  height: 1.0,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: Colors.black87, size: 24),
            onPressed: _isStreaming
                ? null
                : () => _createNewConversation(modeConfig: _activeMode),
            tooltip: 'Tạo đoạn chat mới',
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.black87),
            onSelected: (value) {
              if (value == 'delete') _deleteCurrentConversation();
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    const Icon(Icons.delete_outline, size: 20),
                    const SizedBox(width: 8),
                    Text('Xóa đoạn chat hiện tại',
                        style: GoogleFonts.dongle(fontSize: 20)),
                  ],
                ),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: Colors.grey.shade200, height: 1),
        ),
      ),
      body: Column(
        children: [
          _buildModeBar(),
          if (_activeMode.mode == HisubotMode.roleplay)
            _buildRoleplayTopicBar(),
          Expanded(
            child: !_isInitialized || _isLoadingHistory
                ? Center(
                    child: CircularProgressIndicator(
                      color: accent.withValues(alpha: 0.7),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    itemCount: displayMessages.length,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    itemBuilder: (context, index) => _buildMessageItem(
                      displayMessages[index],
                      isGreeting: _messages.isEmpty &&
                          !_isStreaming &&
                          _pendingUserMessage == null &&
                          index == 0,
                    ),
                  ),
          ),
          if (_messages.isEmpty &&
              !_isStreaming &&
              !_isLoadingHistory &&
              _isInitialized &&
              !isChatBanned)
            _buildQuickPromptsBar(),
          if (_isStreaming && _streamingBotText.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 20, bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Hisubot đang soạn phản hồi...',
                  style: GoogleFonts.dongle(fontSize: 23, color: Colors.grey),
                ),
              ),
            ),
          if (isChatBanned)
            _buildSpamBanBanner()
          else if (_spamWarningBannerText != null)
            _buildSpamWarningBanner()
          else if (_spamGuard?.inProbation == true)
            _buildProbationNoticeBanner(),
          _buildInputArea(canSend, isChatBanned: isChatBanned),
        ],
      ),
    );
  }

  Widget _buildModeBar() {
    final quota = _quota;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _modeTab(
                mode: HisubotMode.free,
                label: 'Gia sư',
                icon: Icons.auto_awesome_rounded,
                color: Colors.blueAccent,
              ),
              const SizedBox(width: 6),
              _modeTab(
                mode: HisubotMode.roleplay,
                label: 'Đóng vai',
                icon: Icons.forum_rounded,
                color: Colors.teal,
              ),
              const SizedBox(width: 6),
              _modeTab(
                mode: HisubotMode.writing,
                label: 'Sửa bài viết',
                icon: Icons.edit_note_rounded,
                color: Colors.deepPurple,
              ),
            ],
          ),
          if (quota != null) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.bolt_rounded,
                  size: 14,
                  color: quota.remainingToday <= 10
                      ? Colors.orange.shade800
                      : Colors.grey.shade500,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Còn ${quota.remainingToday}/${quota.dailyLimit} lượt hỏi hôm nay',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dongle(
                      fontSize: 18,
                      color: quota.remainingToday <= 10
                          ? Colors.orange.shade800
                          : Colors.grey.shade600,
                      fontWeight: quota.remainingToday <= 10
                          ? FontWeight.bold
                          : FontWeight.normal,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _modeTab({
    required HisubotMode mode,
    required String label,
    required IconData icon,
    required Color color,
  }) {
    final selected = _activeMode.mode == mode;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _isStreaming
            ? null
            : () {
                final next = mode == HisubotMode.roleplay
                    ? ChatModeConfig(
                        mode: HisubotMode.roleplay,
                        topicId: _activeMode.topicId,
                      )
                    : ChatModeConfig(mode: mode);
                _switchMode(next);
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? color : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : Colors.grey.shade200,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    size: 16,
                    color: selected ? Colors.white : Colors.grey.shade700),
                const SizedBox(width: 4),
                Text(
                  label,
                  maxLines: 1,
                  style: GoogleFonts.dongle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: selected ? Colors.white : Colors.grey.shade800,
                    height: 1.0,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoleplayTopicBar() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.teal.shade50.withValues(alpha: 0.7),
        border: Border(
          top: BorderSide(color: Colors.teal.shade100),
          bottom: BorderSide(color: Colors.teal.shade100),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: RoleplayTopic.all.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final topic = RoleplayTopic.all[index];
            final isSelected = _activeMode.topicId == topic.id;
            return ChoiceChip(
              avatar: Icon(
                topic.icon,
                size: 16,
                color: isSelected ? Colors.white : Colors.teal.shade700,
              ),
              label: Text(
                topic.title,
                style: GoogleFonts.dongle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : Colors.teal.shade900,
                  height: 1.0,
                ),
              ),
              selected: isSelected,
              showCheckmark: false,
              selectedColor: Colors.teal,
              backgroundColor: Colors.white,
              side: BorderSide(
                color: isSelected ? Colors.teal : Colors.teal.shade200,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
              visualDensity: VisualDensity.compact,
              onSelected: _isStreaming
                  ? null
                  : (_) => _switchMode(
                        ChatModeConfig(
                          mode: HisubotMode.roleplay,
                          topicId: topic.id,
                        ),
                      ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickPromptsBar() {
    final levelTag = _userData?.levelTag ?? 'A1';
    final prompts = _activeMode.quickPrompts(levelTag);
    final accent = _activeMode.accentColor;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: prompts.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final prompt = prompts[index];
            return ActionChip(
              backgroundColor: Colors.white,
              side: BorderSide(color: accent.withValues(alpha: 0.35)),
              shape: const StadiumBorder(),
              label: Text(
                prompt.length > 44 ? '${prompt.substring(0, 44)}...' : prompt,
                style: GoogleFonts.dongle(
                  fontSize: 20,
                  color: accent,
                  fontWeight: FontWeight.bold,
                  height: 1.0,
                ),
              ),
              onPressed: () => _sendMessage(prompt),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMessageItem(ChatMessage msg, {bool isGreeting = false}) {
    final isUser = msg.isUser;
    final accent = _activeMode.accentColor;
    final englishTts = (!isUser && !isGreeting)
        ? ChatModeConfig.extractEnglishForTts(msg.text, _activeMode.mode)
        : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Icon(_activeMode.icon, color: accent, size: 20),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isUser ? accent : Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(isUser ? 20 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 20),
                ),
                boxShadow: [
                  if (!isUser)
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 4,
                        offset: const Offset(0, 2)),
                ],
              ),
              child: isUser
                  ? Text(
                      msg.text,
                      style: IpaText.withIpaFallback(GoogleFonts.dongle(
                        color: Colors.white,
                        fontSize: 26,
                        height: 1.1,
                      )),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MarkdownBody(
                          data: msg.text,
                          extensionSet: hisubotMarkdownExtensionSet(),
                          builders: {
                            'ipa': IpaMarkdownBuilder(
                              ipaColor: Colors.blueGrey.shade800,
                            ),
                          },
                          styleSheet: MarkdownStyleSheet(
                            p: IpaText.withIpaFallback(GoogleFonts.dongle(
                                fontSize: 25,
                                color: Colors.black87,
                                height: 1.12)),
                            h1: IpaText.withIpaFallback(GoogleFonts.dongle(
                                fontSize: 30, fontWeight: FontWeight.bold)),
                            h2: IpaText.withIpaFallback(GoogleFonts.dongle(
                                fontSize: 28, fontWeight: FontWeight.bold)),
                            h3: IpaText.withIpaFallback(GoogleFonts.dongle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: accent)),
                            strong: IpaText.withIpaFallback(GoogleFonts.dongle(
                                fontWeight: FontWeight.bold)),
                            em: IpaText.withIpaFallback(GoogleFonts.dongle(
                                fontStyle: FontStyle.italic)),
                            blockquoteDecoration: BoxDecoration(
                              color: Colors.deepPurple.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border(
                                left: BorderSide(
                                  color: Colors.deepPurple.shade300,
                                  width: 3,
                                ),
                              ),
                            ),
                            blockquotePadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            code: IpaText.withIpaFallback(
                                GoogleFonts.robotoMono(
                                    fontSize: 14,
                                    backgroundColor: Colors.grey.shade100)),
                            listBullet: IpaText.withIpaFallback(
                                GoogleFonts.dongle(fontSize: 25)),
                          ),
                        ),
                        if (englishTts != null) ...[
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: accent,
                                side: BorderSide(
                                    color: accent.withValues(alpha: 0.35)),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () => _speakEnglish(englishTts),
                              icon: const Icon(Icons.volume_up_rounded,
                                  size: 16),
                              label: Text(
                                'Nghe tiếng Anh',
                                style: GoogleFonts.dongle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: accent.withValues(alpha: 0.16),
              radius: 18,
              child: Icon(Icons.person, color: accent, size: 20),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSpamBanBanner() {
    final stage = _spamGuard?.banStage ?? 1;
    final countdown = ChatSpamGuardStatus.formatCountdown(_banRemainingSeconds);
    final reason = _spamGuard?.lastSpamReason;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_clock_rounded, color: Colors.red.shade700, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tạm khóa trò chuyện AI (Mức $stage)',
                        style: GoogleFonts.dongle(
                          fontSize: 23,
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade800,
                          height: 1.0,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.red.shade700,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        countdown,
                        style: GoogleFonts.robotoMono(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  reason != null && reason.isNotEmpty
                      ? '$reason Bạn vẫn có thể học Flashcard, làm bài kiểm tra và ôn câu sai bình thường.'
                      : 'Hệ thống phát hiện hành vi spam. Bạn vẫn có thể học Flashcard và ôn câu sai trong lúc chờ mở khóa.',
                  style: GoogleFonts.dongle(
                    fontSize: 20,
                    color: Colors.red.shade900,
                    height: 1.05,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpamWarningBanner() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.amber.shade400),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded,
              color: Colors.amber.shade900, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _spamWarningBannerText ?? '',
              style: GoogleFonts.dongle(
                fontSize: 21,
                fontWeight: FontWeight.w600,
                color: Colors.amber.shade900,
                height: 1.08,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.close_rounded,
                size: 18, color: Colors.amber.shade900),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: () => setState(() => _spamWarningBannerText = null),
          ),
        ],
      ),
    );
  }

  Widget _buildProbationNoticeBanner() {
    final stage = _spamGuard?.banStage ?? 1;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, color: Colors.orange.shade800, size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Đang trong thời gian thử thách sau gỡ khóa (Mức $stage) — nếu tái phạm spam sẽ tăng mức khóa.',
              style: GoogleFonts.dongle(
                fontSize: 19,
                color: Colors.orange.shade900,
                height: 1.05,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputArea(bool canSend, {bool isChatBanned = false}) {
    final accent = _activeMode.accentColor;
    final int currentLen = _textController.text.length;
    final int maxChars = _activeMode.maxChars;
    final bool showCounter = currentLen >= (maxChars * 0.6).round();
    final bool overLimit = currentLen > maxChars;
    final String hint = isChatBanned
        ? 'Đang tạm khóa trò chuyện AI (${ChatSpamGuardStatus.formatCountdown(_banRemainingSeconds)})...'
        : _activeMode.inputHint;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, -4))
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (showCounter)
            Padding(
              padding: const EdgeInsets.only(right: 60, bottom: 4),
              child: Text(
                '$currentLen/$maxChars ký tự',
                style: GoogleFonts.dongle(
                  fontSize: 18,
                  color: overLimit ? Colors.red : Colors.grey.shade600,
                  fontWeight: overLimit ? FontWeight.bold : FontWeight.normal,
                  height: 1.0,
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F7FA),
                    borderRadius: BorderRadius.circular(24),
                    border: overLimit
                        ? Border.all(color: Colors.red.shade300, width: 1.5)
                        : null,
                  ),
                  child: TextField(
                    controller: _textController,
                    minLines: 1,
                    maxLines: _activeMode.mode == HisubotMode.writing ? 5 : 3,
                    textInputAction: _activeMode.mode == HisubotMode.writing
                        ? TextInputAction.newline
                        : TextInputAction.send,
                    style: GoogleFonts.dongle(fontSize: 26, height: 1.15),
                    decoration: InputDecoration(
                      hintText: hint,
                      hintStyle: GoogleFonts.dongle(
                          fontSize: 25,
                          color: Colors.grey.shade400,
                          height: 1.15),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    enabled: canSend,
                    onSubmitted: _activeMode.mode == HisubotMode.writing
                        ? null
                        : (_) => _sendMessage(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (_isStreaming)
                Tooltip(
                  message: 'Dừng trả lời',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => _cancelActiveStream(persistPartial: true),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(
                        color: Colors.redAccent,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.stop_rounded,
                          color: Colors.white, size: 24),
                    ),
                  ),
                )
              else
                InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: (canSend && !overLimit) ? () => _sendMessage() : null,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (canSend && !overLimit) ? accent : Colors.grey,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.send_rounded,
                        color: Colors.white, size: 24),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
