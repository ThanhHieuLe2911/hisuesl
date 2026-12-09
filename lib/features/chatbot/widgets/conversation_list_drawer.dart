import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/conversation.dart';

class ConversationListDrawer extends StatelessWidget {
  final List<Conversation> conversations;
  final String? currentConversationId;
  final VoidCallback onCreateNew;
  final Function(String) onSelectConversation;
  final Function(String) onDeleteConversation;
  final Function(String, String) onRenameConversation;

  const ConversationListDrawer({
    super.key,
    required this.conversations,
    required this.currentConversationId,
    required this.onCreateNew,
    required this.onSelectConversation,
    required this.onDeleteConversation,
    required this.onRenameConversation,
  });

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: Container(
        color: Colors.white,
        child: Column(
          children: [
            // Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 20),
              decoration: BoxDecoration(
                color: Colors.blueAccent.withValues(alpha: 0.1),
                border: Border(
                  bottom: BorderSide(color: Colors.grey.shade200),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.chat_bubble_outline,
                      color: Colors.blueAccent, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Đoạn chat',
                      style: GoogleFonts.dongle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      Navigator.pop(context);
                      onCreateNew();
                    },
                    icon: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.blueAccent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child:
                          const Icon(Icons.add, color: Colors.white, size: 20),
                    ),
                    tooltip: 'Tạo đoạn chat mới',
                  ),
                ],
              ),
            ),

            // Conversation list
            Expanded(
              child: conversations.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.chat_outlined,
                              size: 64, color: Colors.grey.shade300),
                          const SizedBox(height: 16),
                          Text(
                            'Chưa có đoạn chat nào',
                            style: GoogleFonts.dongle(
                              fontSize: 22,
                              color: Colors.grey.shade500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Nhấn + để tạo mới',
                            style: GoogleFonts.dongle(
                              fontSize: 18,
                              color: Colors.grey.shade400,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: conversations.length,
                      itemBuilder: (context, index) {
                        final conv = conversations[index];
                        final isSelected = conv.id == currentConversationId;
                        return _ConversationTile(
                          conversation: conv,
                          isSelected: isSelected,
                          onTap: () {
                            onSelectConversation(conv.id);
                            Navigator.pop(context);
                          },
                          onDelete: () => _showDeleteDialog(context, conv),
                          onRename: () => _showRenameDialog(context, conv),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, Conversation conv) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Xóa đoạn chat',
          style: GoogleFonts.dongle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Bạn có chắc muốn xóa "${conv.title}" không?\nHành động này không thể hoàn tác.',
          style: GoogleFonts.dongle(fontSize: 22),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Hủy', style: GoogleFonts.dongle(fontSize: 20)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              onDeleteConversation(conv.id);
            },
            child: Text(
              'Xóa',
              style: GoogleFonts.dongle(fontSize: 20, color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  void _showRenameDialog(BuildContext context, Conversation conv) {
    showDialog<void>(
      context: context,
      builder: (_) => _RenameConversationDialog(
        initialTitle: conv.title,
        onSave: (newTitle) => onRenameConversation(conv.id, newTitle),
      ),
    );
  }
}

class _RenameConversationDialog extends StatefulWidget {
  final String initialTitle;
  final void Function(String newTitle) onSave;

  const _RenameConversationDialog({
    required this.initialTitle,
    required this.onSave,
  });

  @override
  State<_RenameConversationDialog> createState() =>
      _RenameConversationDialogState();
}

class _RenameConversationDialogState extends State<_RenameConversationDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialTitle);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Đổi tên đoạn chat',
        style: GoogleFonts.dongle(fontSize: 28, fontWeight: FontWeight.bold),
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        style: GoogleFonts.dongle(fontSize: 24),
        decoration: InputDecoration(
          hintText: 'Nhập tên mới',
          hintStyle: GoogleFonts.dongle(fontSize: 22, color: Colors.grey),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Hủy', style: GoogleFonts.dongle(fontSize: 20)),
        ),
        TextButton(
          onPressed: () {
            final newTitle = _controller.text.trim();
            if (newTitle.isNotEmpty) {
              Navigator.pop(context);
              widget.onSave(newTitle);
            }
          },
          child: Text(
            'Lưu',
            style: GoogleFonts.dongle(fontSize: 20, color: Colors.blueAccent),
          ),
        ),
      ],
    );
  }
}

class _ConversationTile extends StatelessWidget {
  final Conversation conversation;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onRename;

  const _ConversationTile({
    required this.conversation,
    required this.isSelected,
    required this.onTap,
    required this.onDelete,
    required this.onRename,
  });

  @override
  Widget build(BuildContext context) {
    final modeConfig = conversation.modeConfig;
    final accent = modeConfig.accentColor;

    return Material(
      color: isSelected ? accent.withValues(alpha: 0.1) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: isSelected ? accent : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(
                modeConfig.icon,
                size: 20,
                color: isSelected ? accent : Colors.grey.shade600,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conversation.title,
                      style: GoogleFonts.dongle(
                        fontSize: 22,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? accent : Colors.black87,
                        height: 1.0,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 1),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            modeConfig.drawerBadge,
                            style: GoogleFonts.dongle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: accent,
                              height: 1.0,
                            ),
                          ),
                        ),
                        Text(
                          _formatDate(conversation.updatedAt),
                          style: GoogleFonts.dongle(
                            fontSize: 16,
                            color: Colors.grey.shade500,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert,
                    size: 18, color: Colors.grey.shade600),
                onSelected: (value) {
                  if (value == 'rename') {
                    onRename();
                  } else if (value == 'delete') {
                    onDelete();
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'rename',
                    child: Row(
                      children: [
                        const Icon(Icons.edit_outlined, size: 18),
                        const SizedBox(width: 8),
                        Text('Đổi tên',
                            style: GoogleFonts.dongle(fontSize: 18)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        const Icon(Icons.delete_outline,
                            size: 18, color: Colors.red),
                        const SizedBox(width: 8),
                        Text('Xóa',
                            style: GoogleFonts.dongle(
                                fontSize: 18, color: Colors.red)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inDays == 0) {
      return 'Hôm nay ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    } else if (diff.inDays == 1) {
      return 'Hôm qua';
    } else if (diff.inDays < 7) {
      return '${diff.inDays} ngày trước';
    } else {
      return '${date.day}/${date.month}/${date.year}';
    }
  }
}
