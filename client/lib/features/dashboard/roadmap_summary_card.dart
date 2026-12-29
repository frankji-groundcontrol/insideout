import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';
import '../../widgets/guarded_action.dart';
import '../deadlines/due.dart';
import '../project/roadmap_glance_lines.dart';

/// Shared responsive summary card used by both Dashboard "My work" and
/// "Bookmarked" so status, lateness, unread counts, rollup, and bookmark
/// controls follow one consistent visual grammar (including on 390px phones).
class RoadmapSummaryCard extends StatelessWidget {
  const RoadmapSummaryCard({
    super.key,
    required this.read,
    required this.onTap,
    this.lateCount = 0,
    this.unreadCount = 0,
    this.now = const [],
    this.waitsOn = const [],
    this.blocking = const [],
    this.assignedInside = const [],
    this.showBookmarkToggle = true,
  });

  final RoadmapNodeRead read;
  final VoidCallback onTap;
  final int lateCount;
  final int unreadCount;
  final List<ProgressItem> now;
  final List<RoadmapLink> waitsOn;
  final List<RoadmapLink> blocking;
  final List<AssignedNodeRef> assignedInside;
  final bool showBookmarkToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final node = read.node;
    final small = theme.textTheme.bodySmall;
    final days = node.daysLeft;
    final path = [
      read.projectName,
      ...read.ancestors.map((a) => a.title),
    ].join(' › ');
    final bookmarks = showBookmarkToggle
        ? context.watch<BookmarksController?>()
        : null;
    final isSaved = bookmarks?.contains(node.id) ?? false;
    final isPending = bookmarks?.isPending(node.id) ?? false;

    return FieldCard(
      padding: const EdgeInsets.all(Cobalt.space4),
      onTap: onTap,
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
                    if (days != null &&
                        node.deadline != null &&
                        (days < 0 || (days <= 7 && lateCount == 0)))
                      DueChip(daysLeft: days, date: node.deadline!)
                    else if (lateCount > 0)
                      ShadeChip(
                        label: l10n.t('myWork.lateInside', {'n': lateCount}),
                        tone: ShadeTone.danger,
                      ),
                    if (unreadCount > 0)
                      ShadeChip(
                        label: l10n.t('roadmap.bookmarkUnread', {
                          'n': unreadCount,
                        }),
                        tone: ShadeTone.progress,
                      ),
                  ],
                ),
                const SizedBox(height: Cobalt.space2),
                Text(path, style: small),
                if (node.rollup.leaves > 1)
                  Text(
                    l10n.t('roadmap.rollup', {
                      'done': node.rollup.done,
                      'leaves': node.rollup.leaves,
                      'validated': node.rollup.validated,
                    }),
                    style: small,
                  ),
                if (assignedInside.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Cobalt.space1),
                    child: Text(
                      l10n.t('roadmap.bookmarkAssignedInside', {
                        'titles': assignedInside.map((a) => a.title).join(', '),
                      }),
                      style: small?.copyWith(
                        color: palette.fgBrand,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (now.isNotEmpty || waitsOn.isNotEmpty || blocking.isNotEmpty)
                  RoadmapGlanceLines(
                    now: now.where((i) => i.id != node.id).toList(),
                    waitsOn: waitsOn,
                    blocking: blocking,
                  ),
              ],
            ),
          ),
          if (bookmarks != null)
            _BookmarkToggleIcon(
              nodeId: node.id,
              saved: isSaved,
              pending: isPending,
              bookmarks: bookmarks,
            ),
        ],
      ),
    );
  }
}

class _BookmarkToggleIcon extends StatelessWidget {
  const _BookmarkToggleIcon({
    required this.nodeId,
    required this.saved,
    required this.pending,
    required this.bookmarks,
  });

  final String nodeId;
  final bool saved;
  final bool pending;
  final BookmarksController bookmarks;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final palette = Cobalt.of(context);
    return Semantics(
      container: true,
      child: SizedBox.square(
        dimension: Cobalt.controlHeight,
        child: IconButton(
          tooltip: t(saved ? 'roadmap.unbookmark' : 'roadmap.bookmark'),
          icon: pending
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.fgBrand,
                  ),
                )
              : Icon(
                  saved ? Icons.bookmark : Icons.bookmark_border,
                  color: saved ? palette.fgBrand : palette.fgSecondary,
                ),
          onPressed: pending
              ? null
              : () async {
                  final prevMode = saved ? bookmarks.modeOf(nodeId) : null;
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
                                      content: Text(
                                        localizedError(e, t),
                                      ),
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
      ),
    );
  }
}

/// Navigates to the canonical route for a summary card. Preserves the node ID
/// on parentless bookmarked roots so the saved bookmark deep link stays exact.
void openSummaryCard(
  BuildContext context,
  RoadmapNodeRead read, {
  bool preserveNodeId = false,
}) {
  final at = (read.node.parentId == null && !preserveNodeId)
      ? ''
      : '/${read.node.id}';
  context.go('/projects/${read.projectId}/roadmap$at');
}
