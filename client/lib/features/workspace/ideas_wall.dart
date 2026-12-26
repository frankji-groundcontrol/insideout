import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_field.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import 'ideas_grid.dart';
import 'ideas_header.dart';

/// The wall keeps breathing room under the top-right utility block and above
/// the dock (AppScaffold extendBody — the body scrolls behind it).
const double _topInset = AppScaffold.utilityHeight + Cobalt.space2;

/// The capture bar reads as one instrument: capped narrower than the content
/// column on wide screens while staying left-aligned with the wall header.
const double _captureMaxWidth = 720;

/// Stateless layout for the Ideas wall: breadcrumb header, capture bar, and
/// the posters ([IdeasGrid]).
class IdeasWall extends StatelessWidget {
  const IdeasWall({
    super.key,
    required this.workspaceId,
    required this.workspaceTitle,
    required this.ideas,
    required this.capture,
    required this.captureFocus,
    required this.scroll,
    required this.capturing,
    this.captured = 0,
    required this.onCapture,
    required this.onEdit,
    required this.onDrop,
    required this.onConvert,
    required this.onOpenPrd,
    required this.emptyLabel,
  });

  final String workspaceId;
  final String? workspaceTitle;
  final List<Idea> ideas;
  final TextEditingController capture;
  final FocusNode captureFocus;
  final ScrollController scroll;

  /// A capture is on its way; the button waits for it.
  final bool capturing;

  /// Counts the captures: each one clears the search, which could hide it.
  final int captured;
  final VoidCallback onCapture;
  final void Function(Idea idea) onEdit;
  final void Function(Idea idea) onDrop;
  final void Function(Idea idea) onConvert;
  final void Function(Idea idea) onOpenPrd;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = width >= Cobalt.bpDesk
        ? Cobalt.space8
        : width >= Cobalt.bpNarrow
        ? Cobalt.space6
        : Cobalt.space4;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
        child: ListView(
          controller: scroll,
          padding: EdgeInsets.fromLTRB(
            hPad,
            _topInset,
            hPad,
            ProductDock.clearance,
          ),
          children: [
            IdeasHeader(
              workspaceId: workspaceId,
              workspaceTitle: workspaceTitle,
            ),
            const SizedBox(height: Cobalt.space6),
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _captureMaxWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: BlockField(
                            controller: capture,
                            focusNode: captureFocus,
                            hint: l10n.t('idea.captureHint'),
                            onSubmitted: (_) => onCapture(),
                          ),
                        ),
                        const SizedBox(width: Cobalt.space3),
                        BlockButton(
                          label: l10n.t('idea.capture'),
                          busy: capturing,
                          onPressed: onCapture,
                        ),
                      ],
                    ),
                    const SizedBox(height: Cobalt.space2),
                    Text(
                      l10n.t('idea.privateHint'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.fgMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Cobalt.space8),
            if (ideas.isEmpty)
              BlockEmpty(icon: Icons.lightbulb_outline, body: emptyLabel)
            else
              IdeasGrid(
                key: ValueKey(captured),
                ideas: ideas,
                onEdit: onEdit,
                onDrop: onDrop,
                onConvert: onConvert,
                onOpenPrd: onOpenPrd,
              ),
          ],
        ),
      ),
    );
  }
}
