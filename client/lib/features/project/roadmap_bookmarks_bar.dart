import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../theme/block_button.dart';
import '../../theme/block_focus.dart';
import '../../theme/block_menu_item.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import 'roadmap_band_scaffold.dart';

/// Bookmark toggle matching header action height (40px, secondary when saved)
/// plus a compact notify-mode bell selector once saved.
class RoadmapBookmarkButton extends StatelessWidget {
  const RoadmapBookmarkButton({super.key, required this.nodeId});

  final String nodeId;

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksController?>();
    if (bookmarks == null) return const SizedBox.shrink();
    final t = context.watch<Appearance>().t;
    final palette = Cobalt.of(context);
    final saved = bookmarks.contains(nodeId);
    final pending = bookmarks.isPending(nodeId);
    final busy = !bookmarks.loaded || pending;
    final mode = bookmarks.modeOf(nodeId);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BlockButton(
          label: t(saved ? 'roadmap.unbookmark' : 'roadmap.bookmark'),
          icon: saved ? Icons.bookmark : Icons.bookmark_border,
          busy: pending,
          variant: BlockButtonVariant.secondary,
          onPressed: busy
              ? null
              : () async {
                  final prevMode = saved ? mode : null;
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  final sSeq = bookmarks.sessionSeq;
                  final undoText = t('roadmap.bookmarkUndo');
                  final undoLabel = t('roadmap.undo');
                  final ok = await guardWrite(
                    context,
                    () => saved
                        ? bookmarks.remove(nodeId)
                        : bookmarks.add(nodeId),
                  );
                  if (ok && saved && messenger != null) {
                    final expectedIntent = bookmarks.intentOf(nodeId);
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(undoText),
                        action: SnackBarAction(
                          label: undoLabel,
                          onPressed: () {
                            bookmarks
                                .undoRemove(
                                  nodeId,
                                  sessionSeq: sSeq,
                                  expectedIntent: expectedIntent,
                                  notifyMode: prevMode,
                                )
                                .catchError((Object e) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(localizedError(e, t)),
                                    ),
                                  );
                                  return false;
                                });
                          },
                        ),
                      ),
                    );
                  }
                },
        ),
        if (saved) ...[
          const SizedBox(width: Cobalt.space1),
          SizedBox(
            height: Cobalt.controlHeight,
            width: Cobalt.controlHeight,
            child: PopupMenuButton<BookmarkNotifyMode>(
              tooltip: t('roadmap.bookmarkNotify.${mode.name}'),
              enabled: !busy,
              icon: Icon(
                switch (mode) {
                  BookmarkNotifyMode.none => Icons.notifications_off_outlined,
                  BookmarkNotifyMode.node => Icons.notifications_outlined,
                  BookmarkNotifyMode.subtree =>
                    Icons.notifications_active_outlined,
                },
                size: 18,
                color: mode == BookmarkNotifyMode.none
                    ? palette.fgMuted
                    : palette.fgBrand,
              ),
              onSelected: (next) => guardWrite(
                context,
                () => bookmarks.setNotifyMode(nodeId, next),
              ),
              itemBuilder: (_) => [
                for (final m in BookmarkNotifyMode.values)
                  BlockMenuItem(
                    value: m,
                    child: Row(
                      children: [
                        Icon(
                          m == mode ? Icons.check : Icons.circle_outlined,
                          size: 14,
                          color: m == mode ? palette.fgBrand : palette.fgMuted,
                        ),
                        const SizedBox(width: Cobalt.space2),
                        Flexible(child: Text(t('roadmap.bookmarkNotify.${m.name}'))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Compact strip of bookmarked node shortcuts right below the roadmap header.
/// Hides when only 1 bookmark exists and it is already the active opened root.
class RoadmapBookmarksBar extends StatelessWidget {
  const RoadmapBookmarksBar({
    super.key,
    required this.projectId,
    required this.rootId,
    this.view,
  });

  final String projectId;
  final String? rootId;
  final String? view;

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksController?>();
    if (bookmarks == null) return const SizedBox.shrink();
    final all = bookmarks.items;
    final t = context.watch<Appearance>().t;
    if (all.isEmpty && bookmarks.error == null) return const SizedBox.shrink();
    if (all.length == 1 && all.first.id == rootId && bookmarks.error == null) {
      return const SizedBox.shrink();
    }
    if (all.isEmpty && bookmarks.error != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, Cobalt.space2),
        child: RoadmapBandScaffold.capped(
          Wrap(
            spacing: Cobalt.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                t('home.partial'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              BlockButton(
                label: t('common.retry'),
                icon: Icons.refresh,
                size: BlockButtonSize.sm,
                variant: BlockButtonVariant.ghost,
                onPressed: bookmarks.loading ? null : bookmarks.refresh,
              ),
            ],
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
              Icon(Icons.bookmark_outline, size: 16, color: palette.fgBrand),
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
                  view: view,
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
    this.view,
  });

  final RoadmapBookmark bookmark;
  final bool active;
  final bool showProject;
  final String? view;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final label = showProject
        ? '${bookmark.read.projectName} › ${bookmark.read.node.title}'
        : bookmark.read.node.title;
    final hasAlert = bookmark.late > 0 || bookmark.unreadCount > 0;
    return BlockFocus(
      apart: true,
      onActivate: () => context.go(bookmark.pathWithView(view)),
      child: Semantics(
        button: true,
        selected: active,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => context.go(bookmark.pathWithView(view)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: Cobalt.controlHeight,
                maxWidth: 220,
              ),
              child: Center(
                widthFactor: 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Cobalt.space2,
                    vertical: Cobalt.space1 + 2,
                  ),
                  decoration: BoxDecoration(
                    color: active ? palette.brand : palette.surfaceRaised,
                    border: Border.all(
                      color: active ? Cobalt.lightInk : palette.strokeSubtle,
                      width: Cobalt.borderContainer,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasAlert) ...[
                        Container(
                          width: 6,
                          height: 6,
                          color: bookmark.late > 0
                              ? Cobalt.warnAmber
                              : (active ? palette.btnFg : palette.fgBrand),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: active
                                    ? palette.btnFg
                                    : palette.fgPrimary,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
