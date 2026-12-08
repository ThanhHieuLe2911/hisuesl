import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/features/learn/services/api_service.dart';
import 'package:hisuesl/widgets/ipa_markdown.dart';
import 'package:hisuesl/widgets/ipa_text.dart';
import '../services/chat_history_service.dart';
import '../services/user_data_service.dart';
import '../models/conversation.dart';
import '../widgets/conversation_list_drawer.dart';

class HisubotScreen extends StatefulWidget {
  const HisubotScreen({super.key});

  @override
  State<HisubotScreen> createState() => _HisubotScreenState();
}

class _HisubotScreenState extends State<HisubotScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  final ChatHistoryService _chatService = ChatHistoryService();
  final UserDataService _userService = UserDataService();
  UserData? _userData;

  List<Conversation> _conversations = [];
  String? _currentConversationId;

  /// Persisted messages from Firestore ONLY (never mutated directly during AI streaming,
  /// eliminating the race condition where Firestore snapshots overwrote the bot bubble).
  List<ChatMessage> _messages = [];

  /// Separate transient state for the active streaming AI reply.
  bool _isStreaming = false;
  String _streamingBotText = '';
  bool _isLoadingHistory = false;
  bool _isInitialized = false;

  StreamSubscription<List<Conversation>>? _conversationsSubscription;
  StreamSubscription<List<ChatMessage>>? _messagesSubscription;
  StreamSubscription<String>? _aiStreamSubscription;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    _userData = await _userService.getUserData();
    if (!mounted) return;

    // Keep conversation subscription live so Drawer & AppBar update immediately on rename/delete/create.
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
          await _selectConversation(sorted.first.id, isInit: true);
        } else {
          await _createNewConversation();
        }
        if (mounted) {
          setState(() => _isInitialized = true);
        }
      } else if (_currentConversationId != null &&
          !sorted.any((c) => c.id == _currentConversationId)) {
        // Current conversation was deleted elsewhere
        if (sorted.isNotEmpty) {
          await _selectConversation(sorted.first.id, isInit: true);
        } else {
          await _createNewConversation();
        }
      }
    }, onError: (_) {
      if (mounted && !_isInitialized) {
        setState(() => _isInitialized = true);
      }
    });
  }

  ChatMessage _buildGreetingMessage() {
    final userName = _userData?.name ?? 'bạn';
    final levelText = _userData?.levelTag ?? 'Chưa chọn';
    return ChatMessage(
      text: 'Xin chào $userName! Mình là **Hisubot**, gia sư tiếng Anh AI của bạn.\n\n'
          'Trình độ hiện tại: **$levelText**\n'
          'Mình nhớ toàn bộ ngữ cảnh đoạn chat này và các từ bạn hay nhầm. Hãy hỏi mình về từ vựng, ngữ pháp hoặc luyện viết câu nhé!',
      isUser: false,
    );
  }

  Future<void> _createNewConversation() async {
    await _cancelActiveStream();
    try {
      final newConv = await _chatService.createConversation();
      if (!mounted) return;
      await _selectConversation(newConv.id, isInit: true);
    } catch (_) {}
  }

  Future<void> _selectConversation(String conversationId,
      {bool isInit = false}) async {
    if (conversationId == _currentConversationId && !isInit) return;

    await _cancelActiveStream();
    await _messagesSubscription?.cancel();

    if (!mounted) return;
    setState(() {
      _currentConversationId = conversationId;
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

  Future<void> _cancelActiveStream() async {
    await _aiStreamSubscription?.cancel();
    _aiStreamSubscription = null;
    if (mounted && (_isStreaming || _streamingBotText.isNotEmpty)) {
      setState(() {
        _isStreaming = false;
        _streamingBotText = '';
      });
    }
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    final convId = _currentConversationId;
    if (text.isEmpty || !_isInitialized || convId == null || _isStreaming) {
      return;
    }

    // Build multi-turn history from persisted messages BEFORE adding current turn (last 16 turns)
    final recent = _messages.length > 16
        ? _messages.sublist(_messages.length - 16)
        : _messages;
    final historyPayload = recent
        .map((m) => {
              'role': m.isUser ? 'user' : 'model',
              'text': m.text,
            })
        .toList();

    final isFirstUserMessage = _messages.isEmpty;

    _textController.clear();
    setState(() {
      _isStreaming = true;
      _streamingBotText = '';
    });
    _scrollToBottom();

    // Persist user message to Firestore
    await _chatService.saveMessage(convId, text, true);

    // Auto-name brand new conversation from the first question
    if (isFirstUserMessage) {
      final currentTitle = _currentConversationTitle;
      if (currentTitle.startsWith('Đoạn chat ')) {
        final preview = text.length > 32 ? '${text.substring(0, 32)}...' : text;
        unawaited(_chatService.renameConversation(convId, preview));
      }
    }

    final systemPrompt = _userData?.buildSystemPrompt() ??
        'Bạn là Hisubot, gia sư tiếng Anh. Trả lời rõ ràng, dễ hiểu bằng tiếng Việt.';

    final stream = ApiService.postSseStream(
      'chat',
      {
        'message': text,
        'history': historyPayload,
        'system_prompt': systemPrompt,
        'stream': true,
      },
      auth: true,
    );

    _aiStreamSubscription = stream.listen(
      (chunk) {
        if (!mounted) return;
        setState(() {
          _streamingBotText += chunk;
        });
        _scrollToBottom();
      },
      onError: (e) {
        if (!mounted) return;
        final errText = e.toString().replaceFirst('Exception: ', '');
        final fallbackReply =
            'Xin lỗi, Hisubot chưa thể trả lời lúc này.\n\n**Chi tiết:** $errText';
        setState(() {
          _isStreaming = false;
          _streamingBotText = '';
        });
        _chatService.saveMessage(convId, fallbackReply, false);
        _scrollToBottom();
      },
      onDone: () async {
        final finalText = _streamingBotText.trim();
        if (mounted) {
          setState(() {
            _isStreaming = false;
            _streamingBotText = '';
          });
        }
        if (finalText.isNotEmpty) {
          await _chatService.saveMessage(convId, finalText, false);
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
    if (_currentConversationId == null) return 'Hisubot Tutor';
    final conv = _conversations.firstWhere(
      (c) => c.id == _currentConversationId,
      orElse: () => Conversation(
        id: '',
        title: 'Hisubot Tutor',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
    return conv.title;
  }

  List<ChatMessage> get _displayMessages {
    final list = <ChatMessage>[];
    if (_messages.isEmpty && !_isLoadingHistory && !_isStreaming) {
      list.add(_buildGreetingMessage());
    } else {
      list.addAll(_messages);
    }
    if (_isStreaming && _streamingBotText.isNotEmpty) {
      list.add(ChatMessage(text: _streamingBotText, isUser: false));
    }
    return list;
  }

  @override
  void dispose() {
    _aiStreamSubscription?.cancel();
    _messagesSubscription?.cancel();
    _conversationsSubscription?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayMessages = _displayMessages;
    final canSend = _isInitialized && _currentConversationId != null && !_isStreaming;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFFF2F6F9),
      drawer: ConversationListDrawer(
        conversations: _conversations,
        currentConversationId: _currentConversationId,
        onCreateNew: _createNewConversation,
        onSelectConversation: _selectConversation,
        onDeleteConversation: _deleteConversation,
        onRenameConversation: _renameConversation,
      ),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, color: Colors.black87, size: 24),
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.smart_toy_rounded,
                color: Colors.blueAccent, size: 28),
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
            onPressed: _createNewConversation,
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
                        style: GoogleFonts.dongle(fontSize: 18)),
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
          Expanded(
            child: !_isInitialized || _isLoadingHistory
                ? Center(
                    child: CircularProgressIndicator(
                      color: Colors.blueAccent.withValues(alpha: 0.7),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    itemCount: displayMessages.length,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 20),
                    itemBuilder: (context, index) =>
                        _buildMessageItem(displayMessages[index]),
                  ),
          ),
          if (_isStreaming && _streamingBotText.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 20, bottom: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "Hisubot đang suy nghĩ...",
                  style: GoogleFonts.dongle(fontSize: 24, color: Colors.grey),
                ),
              ),
            ),
          _buildInputArea(canSend),
        ],
      ),
    );
  }

  Widget _buildMessageItem(ChatMessage msg) {
    final isUser = msg.isUser;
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
              child: const Icon(Icons.smart_toy_rounded,
                  color: Colors.blueAccent, size: 20),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isUser ? Colors.blueAccent : Colors.white,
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
                  : MarkdownBody(
                      data: msg.text,
                      extensionSet: hisubotMarkdownExtensionSet(),
                      builders: {
                        'ipa': IpaMarkdownBuilder(
                          ipaColor: Colors.blueGrey.shade800,
                        ),
                      },
                      styleSheet: MarkdownStyleSheet(
                        p: IpaText.withIpaFallback(GoogleFonts.dongle(
                            fontSize: 26, color: Colors.black87, height: 1.1)),
                        h1: IpaText.withIpaFallback(GoogleFonts.dongle(
                            fontSize: 32, fontWeight: FontWeight.bold)),
                        h2: IpaText.withIpaFallback(GoogleFonts.dongle(
                            fontSize: 30, fontWeight: FontWeight.bold)),
                        h3: IpaText.withIpaFallback(GoogleFonts.dongle(
                            fontSize: 28, fontWeight: FontWeight.bold)),
                        strong: IpaText.withIpaFallback(
                            GoogleFonts.dongle(fontWeight: FontWeight.bold)),
                        em: IpaText.withIpaFallback(GoogleFonts.dongle(
                            fontStyle: FontStyle.italic)),
                        code: IpaText.withIpaFallback(GoogleFonts.robotoMono(
                            fontSize: 14,
                            backgroundColor: Colors.grey.shade100)),
                        listBullet: IpaText.withIpaFallback(
                            GoogleFonts.dongle(fontSize: 26)),
                      ),
                    ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: Colors.blue.shade100,
              radius: 18,
              child:
                  const Icon(Icons.person, color: Colors.blueAccent, size: 20),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInputArea(bool canSend) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, -4))
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F7FA),
                borderRadius: BorderRadius.circular(30),
              ),
              child: TextField(
                controller: _textController,
                style: GoogleFonts.dongle(fontSize: 28, height: 1.2),
                decoration: InputDecoration(
                  hintText: 'Nhập câu hỏi...',
                  hintStyle: GoogleFonts.dongle(
                      fontSize: 28, color: Colors.grey.shade400, height: 1.2),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.only(bottom: 8),
                ),
                enabled: canSend,
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
          ),
          const SizedBox(width: 12),
          InkWell(
            onTap: canSend ? _sendMessage : null,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: canSend ? Colors.blueAccent : Colors.grey,
                shape: BoxShape.circle,
              ),
              child:
                  const Icon(Icons.send_rounded, color: Colors.white, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}
