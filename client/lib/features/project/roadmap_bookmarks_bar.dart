import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import 'roadmap_band_scaffold.dart';

/// Toggle button for bookmarking or unbookmarking a single roadmap node.
/// Disabled while bookmarks load or a write for [nodeId] is in flight, and
/// captures explicit add/remove intent at build time.
class RoadmapBookmarkButton extends StatelessWidget {
  const RoadmapBookmarkButton({super.key, required this.nodeId});

  final String nodeId;

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksController?>();
    if (bookmarks == null) return const SizedBox.shrink();
    final t = context.watch<Appearance>().t;
    final saved = bookmarks.contains(nodeId);
    final busy = !bookmarks.loaded || bookmarks.isPending(nodeId);
    return BlockButton(
      label: t(saved ? 'roadmap.unbookmark' : 'roadmap.bookmark'),
      icon: saved ? Icons.bookmark : Icons.bookmark_border,
      size: BlockButtonSize.sm,
      variant: saved
          ? BlockButtonVariant.primary
          : BlockButtonVariant.secondary,
      onPressed: busy
          ? null
          : () => guardWrite(
              context,
              () => saved ? bookmarks.remove(nodeId) : bookmarks.add(nodeId),
            ),
    );
  }
}

/// Compact strip of bookmarked node shortcuts right below the roadmap header.
/// Shows nodes from the current project first, highlighting the active root.
class RoadmapBookmarksBar extends StatelessWidget {
  const RoadmapBookmarksBar({
    super.key,
    required this.projectId,
    required this.rootId,
  });

  final String projectId;
  final String? rootId;

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksController?>();
    if (bookmarks == null) return const SizedBox.shrink();
    final all = bookmarks.items;
    final t = context.watch<Appearance>().t;
    if (all.isEmpty && bookmarks.error == null) return const SizedBox.shrink();
    if (all.isEmpty && bookmarks.error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, Cobalt.space2),
        child: RoadmapBandScaffold.capped(
          Align(
            alignment: Alignment.centerLeft,
            child: BlockButton(
              label: t('common.retry'),
              icon: Icons.refresh,
              size: BlockButtonSize.sm,
              variant: BlockButtonVariant.ghost,
              onPressed: bookmarks.loading ? null : bookmarks.refresh,
            ),
          ),
        ),
      );
    }
    final palette = Cobalt.of(context);
    final here = all.where((b) => b.read.projectId == projectId);
    final elsewhere = all.where((b) => b.read.projectId != projectId);
    final ordered = [...here, ...elsewhere];
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, Cobalt.space2),
      child: RoadmapBandScaffold.capped(
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Icon(Icons.bookmark_outline, size: 16, color: palette.brand),
              const SizedBox(width: Cobalt.space2),
              Text(
                t('roadmap.bookmarks'),
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const SizedBox(width: Cobalt.space2),
              for (final b in ordered) ...[
                _BookmarkChip(
                  bookmark: b,
                  active: b.id == rootId,
                  showProject: b.read.projectId != projectId,
                ),
                const SizedBox(width: Cobalt.space2),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BookmarkChip extends StatelessWidget {
  const _BookmarkChip({
    required this.bookmark,
    required this.active,
    required this.showProject,
  });

  final RoadmapBookmark bookmark;
  final bool active;
  final bool showProject;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final label = showProject
        ? '${bookmark.read.projectName} › ${bookmark.read.node.title}'
        : bookmark.read.node.title;
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? palette.brand : palette.surfaceRaised,
        child: InkWell(
          onTap: () => context.go(bookmark.path),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Cobalt.space2,
              vertical: Cobalt.space1,
            ),
            decoration: BoxDecoration(
              border: Border.all(
                color: active ? palette.brand : palette.strokeSubtle,
              ),
            ),
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: active ? palette.btnFg : palette.fgPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
