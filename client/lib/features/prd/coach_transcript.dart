import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../widgets/rich_markdown_selection.dart';
import 'coach_column.dart';
import 'coach_message.dart';
import 'coach_pictures.dart';

/// The messages of a chat, for both coaches. It opens at the person's last
/// question; the reply grows downwards from there and older messages upwards,
/// so text being read never moves.
class CoachTranscript extends StatefulWidget {
  const CoachTranscript({
    super.key,
    required this.messages,
    required this.busy,
    required this.shelf,
    this.tail = const [],
    this.footer,
    this.onUndoWrite,
  });

  final List<ChatMessage> messages;

  /// The coach is answering: nothing can be undone now.
  final bool busy;

  /// Where the pictures of the messages come from.
  final PictureShelf shelf;

  /// What follows the last message.
  final List<Widget> tail;

  /// Stays under the messages, and scrolls by itself when it is too high.
  final Widget? footer;

  /// Undoes one section the coach wrote; null offers no Undo.
  final Future<void> Function(String writeId)? onUndoWrite;

  @override
  State<CoachTranscript> createState() => _CoachTranscriptState();
}

class _CoachTranscriptState extends State<CoachTranscript> {
  static const _question = Key('coach-last-question');

  bool undoing = false;
  Object? refused; // why the last Undo did nothing

  @override
  void didUpdateWidget(CoachTranscript old) {
    super.didUpdateWidget(old);
    if (widget.busy) refused = null; // the talk goes on
  }

  Future<void> _undo(String writeId) async {
    setState(() {
      undoing = true;
      refused = null;
    });
    try {
      await widget.onUndoWrite!(writeId);
    } catch (e) {
      refused = e;
    } finally {
      if (mounted) setState(() => undoing = false);
    }
  }

  Widget _row(ChatMessage message) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Cobalt.space6),
    child: SelectionLines(
      child: CoachMessage(
        message: message,
        shelf: widget.shelf,
        onUndo: widget.onUndoWrite == null ? null : _undo,
        canUndo: !undoing && !widget.busy,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final footer = widget.footer;
    final refused = this.refused;
    if (footer == null && refused == null) return _messages();
    return LayoutBuilder(
      builder: (_, box) => Column(
        children: [
          Expanded(child: _messages()),
          if (refused != null) _notUndone(refused),
          if (footer != null)
            ConstrainedBox(
              // Not all of it, on a phone with its keyboard up.
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.7),
              child: SingleChildScrollView(child: footer),
            ),
        ],
      ),
    );
  }

  Widget _notUndone(Object error) {
    final t = context.watch<Appearance>().t;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space6,
        vertical: Cobalt.space2,
      ),
      child: Semantics(
        liveRegion: true,
        child: CoachNotice(
          message: writeError(error, t, failedKey: 'coach.notUndone'),
          accent: Cobalt.warnAmber,
        ),
      ),
    );
  }

  Widget _messages() {
    final messages = widget.messages;
    final last = messages.lastIndexWhere((m) => m.role == 'user');
    final start = last < 0 ? 0 : last;
    final list = CustomScrollView(
      // A question sent or taken back: a new view, which starts at the last one.
      key: ValueKey(messages.where((m) => m.role == 'user').length),
      center: _question,
      slivers: [
        SliverList.builder(
          itemCount: start,
          itemBuilder: (_, i) => _row(messages[start - 1 - i]),
        ),
        SliverPadding(
          key: _question,
          padding: const EdgeInsets.symmetric(vertical: Cobalt.space4),
          sliver: SliverList.list(
            children: [
              for (final m in messages.skip(start)) _row(m),
              ...widget.tail,
            ],
          ),
        ),
      ],
    );
    return MarkdownSelection(child: list);
  }
}
