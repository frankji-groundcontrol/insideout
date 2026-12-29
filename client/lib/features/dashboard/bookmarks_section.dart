import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';
import '../../widgets/guarded_action.dart';
import '../deadlines/due.dart';

/// Bookmarked roadmap nodes on the Dashboard: quick shortcuts to any tree the
/// person wants to manage or follow across projects and roles.
class BookmarksSection extends StatefulWidget {
  const BookmarksSection({super.key});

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
    final items = bookmarks.items;
    final l10n = context.watch<Appearance>();
    if (items.isEmpty && bookmarks.error == null) {
      return const SizedBox.shrink();
    }
    final visible = _expanded ? items : items.take(_limit);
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
              Icon(
                Icons.bookmark_outline,
                size: 20,
                color: Cobalt.of(context).brand,
              ),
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
            Row(
              children: [
                Expanded(child: BlockBanner(message: l10n.t('home.partial'))),
                const SizedBox(width: Cobalt.space3),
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
            const SizedBox(height: Cobalt.space2),
            _BookmarkCard(bookmark: b),
          ],
        ],
      ),
    );
  }
}

class _BookmarkCard extends StatelessWidget {
  const _BookmarkCard({required this.bookmark});

  final RoadmapBookmark bookmark;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final bookmarks = context.watch<BookmarksController>();
    final e = bookmark.read;
    final node = e.node;
    final small = theme.textTheme.bodySmall;
    final path = [e.projectName, ...e.ancestors.map((a) => a.title)].join(' › ');
    return FieldCard(
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space4,
        vertical: Cobalt.space3,
      ),
      onTap: () => context.go(bookmark.path),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Cobalt.space2,
                  runSpacing: Cobalt.space1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(node.title, style: theme.textTheme.titleMedium),
                    ShadeChip(
                      label: l10n.t('roadmap.status.${node.status}'),
                      tone: ShadeChip.fromStatus(node.status),
                    ),
                    if (node.daysLeft != null &&
                        node.deadline != null &&
                        node.daysLeft! <= 7)
                      DueChip(daysLeft: node.daysLeft!, date: node.deadline!),
                  ],
                ),
                const SizedBox(height: Cobalt.space1),
                Text(path, style: small),
                if (node.rollup.leaves > 1)
                  Text(
                    l10n.t('roadmap.rollupShort', {
                      'done': node.rollup.done,
                      'leaves': node.rollup.leaves,
                    }),
                    style: small,
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.t('roadmap.unbookmark'),
            icon: Icon(Icons.bookmark, color: Cobalt.of(context).brand),
            onPressed: bookmarks.isPending(node.id)
                ? null
                : () => guardWrite(context, () => bookmarks.remove(node.id)),
          ),
        ],
      ),
    );
  }
}
