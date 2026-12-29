import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import 'roadmap_summary_card.dart';

/// Bookmarked roadmap nodes on the Dashboard, excluding nodes already shown as
/// top-level "My work" roots so work is never duplicated.
class BookmarksSection extends StatefulWidget {
  const BookmarksSection({super.key, this.excludeIds = const {}});

  final Set<String> excludeIds;

  @override
  State<BookmarksSection> createState() => _BookmarksSectionState();
}

class _BookmarksSectionState extends State<BookmarksSection> {
  static const _limit = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksController?>();
    if (bookmarks == null) return const SizedBox.shrink();
    final items = [
      for (final b in bookmarks.items)
        if (!widget.excludeIds.contains(b.id)) b,
    ];
    final l10n = context.watch<Appearance>();
    if (items.isEmpty && bookmarks.error == null) {
      return const SizedBox.shrink();
    }
    final visible = _expanded ? items : items.take(_limit);
    final palette = Cobalt.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.bookmark_outline, size: 20, color: palette.fgBrand),
              Text(
                l10n.t('roadmap.bookmarks'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (items.length > _limit)
                BlockButton(
                  label: _expanded
                      ? l10n.t('home.myWork.showFewer')
                      : l10n.t('home.myWork.showAll', {'n': items.length}),
                  icon: _expanded ? Icons.expand_less : Icons.expand_more,
                  size: BlockButtonSize.sm,
                  variant: BlockButtonVariant.ghost,
                  onPressed: () => setState(() => _expanded = !_expanded),
                ),
            ],
          ),
          if (bookmarks.error != null) ...[
            const SizedBox(height: Cobalt.space2),
            Wrap(
              spacing: Cobalt.space3,
              runSpacing: Cobalt.space2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: BlockBanner(message: l10n.t('home.partial')),
                ),
                BlockButton(
                  label: l10n.t('common.retry'),
                  icon: Icons.refresh,
                  size: BlockButtonSize.sm,
                  variant: BlockButtonVariant.secondary,
                  onPressed: bookmarks.refresh,
                ),
              ],
            ),
          ],
          for (final b in visible) ...[
            const SizedBox(height: Cobalt.space3),
            RoadmapSummaryCard(
              read: b.read,
              lateCount: b.late,
              unreadCount: b.unreadCount,
              waitsOn: b.waitsOn,
              blocking: b.blocking,
              onTap: () => context.go(b.path),
            ),
          ],
        ],
      ),
    );
  }
}
