import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import 'roadmap_band_scaffold.dart';

/// The roadmap's title block, optional bookmark button, and "New item" button.
class RoadmapHeader extends StatelessWidget {
  const RoadmapHeader({
    super.key,
    required this.compact,
    required this.viewChoices,
    required this.onAdd,
    this.bookmarkAction,
    this.breadcrumb,
    this.title,
    this.about,
    this.top = 64,
    this.windowed = false,
  });

  /// In a node's window: the title bar already names the node, so the big
  /// title goes, and the toggles wrap cleanly with the action buttons.
  final bool windowed;

  /// The room above the title: the page clears the utility block; a node's
  /// window has none.
  final double top;

  final bool compact;
  final List<Widget> viewChoices;

  /// Null hides "New item": the caller may not write where it would add.
  final VoidCallback? onAdd;

  /// Optional bookmark button for the opened node.
  final Widget? bookmarkAction;

  /// The path back to the whole tree, when a node is open as its own tree.
  final Widget? breadcrumb;

  /// The project's name or the opened node's title; "ROADMAP" until known.
  final String? title;

  /// The project's own description, on the whole tree.
  final String? about;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final add = onAdd == null
        ? null
        : BlockButton(
            label: l10n.t('roadmap.newItem'),
            icon: Icons.add,
            onPressed: onAdd,
          );
    if (windowed) return _buildWindowed(add);
    return _buildPage(context, l10n, add);
  }

  Widget _buildWindowed(Widget? add) => Padding(
    padding: EdgeInsets.fromLTRB(24, top, 24, 4),
    child: RoadmapBandScaffold.capped(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ?breadcrumb,
          const SizedBox(height: Cobalt.space2),
          // Wrap controls and actions together so narrow 320px windows never overflow.
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [...viewChoices, ?bookmarkAction, ?add],
          ),
        ],
      ),
    ),
  );

  Widget _buildPage(BuildContext context, Appearance l10n, Widget? add) {
    final theme = Theme.of(context);
    final name = l10n.t('roadmap.title').toUpperCase();
    final titleStyle = (breadcrumb != null || compact)
        ? theme.textTheme.headlineMedium
        : theme.textTheme.displaySmall;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?breadcrumb,
        if (breadcrumb == null && title != null)
          Text(name, style: theme.textTheme.labelSmall),
        Text(
          title ?? name,
          key: const Key('roadmap-title'),
          style: titleStyle,
        ),
        if (about?.trim() case final about? when about.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            about,
            style: theme.textTheme.bodyLarge,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(24, top, 24, 8),
      child: RoadmapBandScaffold.capped(
        compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  heading,
                  const SizedBox(height: Cobalt.space3),
                  Wrap(
                    spacing: Cobalt.space2,
                    runSpacing: Cobalt.space2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [...viewChoices, ?bookmarkAction, ?add],
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: heading),
                  if (bookmarkAction != null) ...[
                    bookmarkAction!,
                    const SizedBox(width: Cobalt.space2),
                  ],
                  ?add,
                ],
              ),
      ),
    );
  }
}
