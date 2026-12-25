import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../api/open_url_stub.dart'
    if (dart.library.ui_web) '../../api/open_url_web.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../widgets/rich_markdown.dart';
import 'coach_column.dart';
import 'coach_picture.dart';
import 'coach_pictures.dart';

/// One message of the coach transcript: its pictures and text, then a link to every other
/// PRD the coach read for it and a line for every section it wrote. Both are
/// shown even when no text followed.
class CoachMessage extends StatelessWidget {
  const CoachMessage({
    super.key,
    required this.message,
    required this.shelf,
    this.onUndo,
    this.canUndo = true,
  });

  final ChatMessage message;
  final PictureShelf shelf;

  /// Undoes one write by its id; null offers no Undo, and a false [canUndo]
  /// blocks it for now.
  final void Function(String writeId)? onUndo;
  final bool canUndo;

  static const _interrupted = '\n\n[interrupted]';
  static const _truncated =
      '\n\n[response truncated — hit the token limit; ask me to continue]';

  /// The server ends a cut-off answer with a fixed English marker
  /// (agent/coach.go, truncatedMarker in agent/coach_loop.go); it renders in
  /// the reader's locale instead (USER-08).
  String _displayText(TFn t) {
    final content = message.content;
    String without(String marker) =>
        content.substring(0, content.length - marker.length);
    if (content.endsWith(_interrupted)) {
      return "${without(_interrupted)}${t('coach.interruptedSuffix')}";
    }
    if (content.endsWith(_truncated)) {
      return "${without(_truncated)}\n\n${t('coach.cutOff')}";
    }
    return content;
  }

  /// A new tab in a browser: leaving this page would drop unsaved edits and cut
  /// off a reply still streaming. The apps put it on top, for the same reason.
  void _open(BuildContext context, MessageSource source) {
    final path = '/prd/${source.id}';
    if (!openExternalUrl(Uri.base.resolve(path).toString())) context.push(path);
  }

  /// What the person typed stays as typed; the coach writes Markdown. The slab
  /// is dark in both themes, so its tables and links take the dark palette.
  Widget _body(BuildContext context, String text) {
    final style = cobaltSerif(
      Cobalt.of(context),
      size: 17.5,
      color: coachInk(context),
      weight: FontWeight.w400,
      height: 1.45,
    );
    if (message.role == 'user') return SelectableText(text, style: style);
    return Theme(
      data: cobaltTheme(Cobalt.dark, brightness: Brightness.dark),
      child: RichMarkdown(text, style: style),
    );
  }

  Widget _change(BuildContext context, TFn t, PrdWrite write) {
    final style = cobaltSerif(
      Cobalt.of(context),
      size: 14,
      color: coachInk(context),
    );
    final undo = onUndo;
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space4),
      child: Wrap(
        spacing: Cobalt.space3,
        runSpacing: Cobalt.space2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            t('coach.changed', {'section': t('prd.sections.${write.section}')}),
            style: style,
          ),
          if (write.undone)
            Text(t('coach.undone'), style: style)
          else if (undo != null)
            CoachPrompt(
              label: t('coach.undo'),
              onTap: canUndo ? () => undo(write.id) : null,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message.content.isNotEmpty || message.images.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Cobalt.space6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  coachRoleLabel(t, message.role),
                  style: cobaltSerif(
                    Cobalt.of(context),
                    size: 12,
                    color: coachInk(context).withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: Cobalt.space1),
                if (message.images.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: Cobalt.space2,
                    ),
                    child: Wrap(
                      spacing: Cobalt.space3,
                      runSpacing: Cobalt.space3,
                      children: [
                        for (final image in message.images)
                          CoachPicture(
                            key: ValueKey(image.id),
                            image: image,
                            shelf: shelf,
                          ),
                      ],
                    ),
                  ),
                if (message.content.isNotEmpty) _body(context, _displayText(t)),
              ],
            ),
          ),
        if (message.sources.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Cobalt.space6),
            child: Wrap(
              spacing: Cobalt.space2,
              runSpacing: Cobalt.space2,
              children: [
                for (final source in message.sources)
                  CoachPrompt(
                    label: t('coach.sourceRead', {'title': source.title}),
                    onTap: () => _open(context, source),
                  ),
              ],
            ),
          ),
        for (final write in message.changes) _change(context, t, write),
      ],
    );
  }
}
