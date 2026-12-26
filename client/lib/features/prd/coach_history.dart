import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_field.dart';
import '../../theme/block_focus.dart';
import '../../theme/block_form.dart';
import '../../theme/block_icon_button.dart';
import '../../theme/block_menu_item.dart';
import '../../theme/block_modal.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import 'coach_column.dart';

/// The person's chats on this PRD, last used first. It asks for them each time
/// it is opened.
class CoachHistory extends StatefulWidget {
  const CoachHistory({
    super.key,
    required this.load,
    required this.openId,
    required this.busy,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
    required this.onBack,
  });

  /// The chats holding every word of the search; all of them for ''.
  final Future<List<Conversation>> Function(String search) load;
  final String? openId;

  /// The coach is answering in the open chat, which must then stay open.
  final bool busy;

  /// False when the chat could not be opened.
  final Future<bool> Function(Conversation chat) onOpen;

  /// Throws when the name was not saved.
  final Future<void> Function(String id, String title) onRename;
  final Future<void> Function(String id) onDelete;
  final VoidCallback onBack;

  @override
  State<CoachHistory> createState() => _CoachHistoryState();
}

class _CoachHistoryState extends State<CoachHistory> {
  late Future<List<Conversation>> _chats = widget.load('');
  final _search = TextEditingController();
  Timer? _typing;

  /// The search the list shows or is fetching.
  String _asked = '';

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _find() {
    _typing?.cancel();
    if (_search.text.trim() != _asked) _reload();
  }

  void _typed(String _) {
    setState(() {}); // the clear button
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300), _find);
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _chats = widget.load(_asked = _search.text.trim());
    });
  }

  Future<void> _open(Conversation chat) async {
    if (chat.id == widget.openId || await widget.onOpen(chat)) {
      if (mounted) widget.onBack();
    } else {
      _reload();
    }
  }

  Future<void> _rename(Conversation chat) async {
    final t = context.read<Appearance>().t;
    final values = await showBlockForm(
      context: context,
      title: t('coach.renameChat'),
      confirmLabel: t('common.save'),
      fields: [
        BlockFormField(
          label: t('coach.chatName'),
          initial: chat.title,
          maxLength: 120, // the server's limit
        ),
      ],
      onSubmit: (values) async {
        final title = values.single.trim();
        // Unchanged is no name of their own: it may be the first message.
        if (title != chat.title) await widget.onRename(chat.id, title);
      },
    );
    if (values != null) _reload();
  }

  Future<void> _delete(Conversation chat) async {
    final t = context.read<Appearance>().t;
    final ok = await showBlockConfirm(
      context: context,
      title: t('coach.deleteChat'),
      message: t('coach.deleteChatBody'),
      confirmText: t('common.delete'),
      danger: true,
    );
    if (!ok) return;
    await widget.onDelete(chat.id);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    // The slab is dark in both themes. Dialogs open from this state's own
    // context, outside this theme.
    return Theme(
      data: cobaltTheme(Cobalt.dark, brightness: Brightness.dark),
      child: Column(
        children: [
          if (widget.busy)
            CoachNotice(message: t('coach.chatBusy'), accent: Cobalt.warnAmber),
          _group(_searchBox(t)),
          Expanded(
            child: _group(
              FutureBuilder(
                future: _chats,
                builder: (context, snap) {
                  if (snap.data case final chats?) {
                    if (chats.isEmpty && _asked.isNotEmpty) {
                      return Align(
                        alignment: Alignment.topLeft,
                        child: Padding(
                          padding: const EdgeInsets.all(Cobalt.space3),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(t('coach.noChatFound')),
                          ),
                        ),
                      );
                    }
                    return ListView(
                      children: [for (final chat in chats) _row(chat)],
                    );
                  }
                  return readGate(snap, _reload);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// For screen readers. In one list with the rest of the window the search box
  /// would be moved when results or the clear button appear, and on the web a
  /// moved box loses the focus in the middle of a word.
  Widget _group(Widget child) =>
      Semantics(container: true, explicitChildNodes: true, child: child);

  Widget _searchBox(String Function(String) t) => Padding(
    padding: const EdgeInsets.all(Cobalt.space3),
    child: Row(
      children: [
        Expanded(
          child: BlockField(
            controller: _search,
            hint: t('coach.searchChats'),
            dense: true,
            maxLength: 200, // the server's limit
            textInputAction: TextInputAction.search,
            onChanged: _typed,
            onSubmitted: (_) => _find(),
          ),
        ),
        if (_search.text.isNotEmpty) ...[
          const SizedBox(width: Cobalt.space2),
          BlockIconButton(
            icon: Icons.close,
            tooltip: t('coach.clearSearch'),
            onPressed: () {
              _search.clear();
              setState(() {});
              _find();
            },
          ),
        ],
      ],
    ),
  );

  Widget _row(Conversation chat) {
    final open = chat.id == widget.openId;
    return _ChatRow(
      key: ValueKey(chat.id),
      chat: chat,
      open: open,
      onTap: open || !widget.busy ? () => _open(chat) : null,
      onRename: () => _rename(chat),
      onDelete: open && widget.busy ? null : () => _delete(chat),
    );
  }
}

class _ChatRow extends StatelessWidget {
  const _ChatRow({
    super.key,
    required this.chat,
    required this.open,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final Conversation chat;
  final bool open;

  /// Null while the row must wait for a reply.
  final VoidCallback? onTap;
  final VoidCallback onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final palette = Cobalt.of(context);
    final when = timeAgo(chat.lastMessageAt, t);
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: open ? palette.brand : Colors.transparent,
            width: 4,
          ),
          bottom: BorderSide(color: palette.strokeSubtle),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: BlockFocus(
              enabled: onTap != null,
              onActivate: onTap,
              child: Semantics(
                button: true,
                enabled: onTap != null,
                selected: open,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: Opacity(
                    opacity: onTap == null ? 0.5 : 1,
                    child: _text(
                      context,
                      chat.title.isEmpty ? t('coach.newChat') : chat.title,
                      open ? '${t('coach.chatCurrent')} · $when' : when,
                    ),
                  ),
                ),
              ),
            ),
          ),
          PopupMenuButton<VoidCallback>(
            icon: Icon(Icons.more_vert, color: palette.fgSecondary),
            tooltip: t('coach.chatMenu'),
            onSelected: (act) => act(),
            itemBuilder: (_) => [
              BlockMenuItem(
                value: onRename,
                child: Text(t('coach.renameChat')),
              ),
              BlockMenuItem(
                value: onDelete,
                enabled: onDelete != null,
                child: Text(t('coach.deleteChat')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _text(BuildContext context, String title, String when) {
    final palette = Cobalt.of(context);
    Text line(String text, double size, Color color) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: cobaltSerif(palette, size: size, color: color),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space3,
        vertical: Cobalt.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          line(title, 16, palette.fgPrimary),
          if (chat.match.isNotEmpty) line(chat.match, 14, palette.fgSecondary),
          line(when, 12, palette.fgSecondary),
        ],
      ),
    );
  }
}
