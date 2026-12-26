import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import 'roadmap_band_scaffold.dart';

/// The roadmap's title block and its "New item" button.
///
/// [compact] (a phone-width screen) stacks them: beside the button the title
/// was squeezed until "ROADMAP" broke mid-word at 390px. The view toggles,
/// which no longer fit the top-right utility cluster there, are passed in and
/// sit with the button. On a wide screen it keeps to the column the views
/// below it are centred in.
class RoadmapHeader extends StatelessWidget {
  const RoadmapHeader({
    super.key,
    required this.compact,
    required this.viewChoices,
    required this.onAdd,
    this.breadcrumb,
    this.title,
    this.about,
    this.top = 64,
    this.windowed = false,
  });

  /// In a node's window: the title bar already names the node, so the big
  /// title goes, and the toggles share one row with the
  /// button.
  final bool windowed;

  /// The room above the title: the page clears the utility block; a node's
  /// window has none.
  final double top;

  final bool compact;
  final List<Widget> viewChoices;

  /// Null hides "New item": the caller may not write where it would add.
  final VoidCallback? onAdd;

  /// The path back to the whole tree, when a node is open as its own tree.
  final Widget? breadcrumb;

  /// The project's name or the opened node's title; "ROADMAP" until known.
  final String? title;

  /// The project's own description, on the whole tree.
  final String? about;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final name = l10n.t('roadmap.title').toUpperCase();
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?breadcrumb,
        if (breadcrumb == null && title != null)
          Text(name, style: theme.textTheme.labelSmall),
        Text(
          title ?? name,
          key: const Key('roadmap-title'),
          style: theme.textTheme.displaySmall,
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
    final add = onAdd == null
        ? null
        : BlockButton(
            label: l10n.t('roadmap.newItem'),
            icon: Icons.add,
            onPressed: onAdd,
          );
    if (windowed) {
      return Padding(
        padding: EdgeInsets.fromLTRB(24, top, 24, 4),
        child: RoadmapBandScaffold.capped(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ?breadcrumb,
              const SizedBox(height: Cobalt.space2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: Cobalt.space2,
                      runSpacing: Cobalt.space2,
                      children: viewChoices,
                    ),
                  ),
                  if (add != null) ...[
                    const SizedBox(width: Cobalt.space2),
                    add,
                  ],
                ],
              ),
            ],
          ),
        ),
      );
    }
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
                    children: [...viewChoices, ?add],
                  ),
                ],
              )
            : Row(
                children: [
                  Expanded(child: heading),
                  ?add,
                ],
              ),
      ),
    );
  }
}
