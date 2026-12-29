import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../my_work/my_work_data.dart';
import 'my_work_root_card.dart';

/// One GET /roadmap/mine for all workspaces. Count all roots needing
/// attention even when the preview is collapsed.
class MyWorkSection extends StatefulWidget {
  const MyWorkSection({super.key, this.onPressedCount, this.future});

  /// Called once with how many roots have overdue or high-risk Now work, or
  /// with null when the read failed: the page then says so and offers a retry.
  final ValueChanged<int?>? onPressedCount;

  /// Optional pre-started future from [DashboardPage] so attention counts load
  /// even when a long Bookmarks list pushes this section out of view.
  final Future<List<MyRoadmapRoot>>? future;

  @override
  State<MyWorkSection> createState() => _MyWorkSectionState();
}

class _MyWorkSectionState extends State<MyWorkSection> {
  late final Future<List<MyRoadmapRoot>> _future;

  @override
  void initState() {
    super.initState();
    // A failed read leaves the rest of the landing as it is.
    _future = (widget.future ?? context.read<Session>().api.listMyRoadmap())
        .then((roots) {
          if (mounted) {
            widget.onPressedCount?.call(roots.where((r) => r.pressed).length);
          }
          return roots;
        })
        .catchError((Object _) {
          if (mounted) widget.onPressedCount?.call(null);
          return const <MyRoadmapRoot>[];
        });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        final roots = snap.data ?? const <MyRoadmapRoot>[];
        if (roots.isEmpty) return const SizedBox.shrink();
        return MyWorkPreview(roots: roots);
      },
    );
  }
}

class MyWorkPreview extends StatefulWidget {
  const MyWorkPreview({super.key, required this.roots});

  final List<MyRoadmapRoot> roots;

  @override
  State<MyWorkPreview> createState() => _MyWorkPreviewState();
}

class _MyWorkPreviewState extends State<MyWorkPreview> {
  static const _limit = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksController?>();
    final roots = _byPriority(widget.roots, bookmarks);
    final visible = _expanded ? roots : roots.take(_limit);
    final l10n = context.watch<Appearance>();
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l10n.t('home.myWork'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final (label, icon, path) in const [
                ('deadline.title', Icons.event_outlined, '/deadlines'),
                ('myWork.open', Icons.account_tree_outlined, '/my-work'),
              ])
                BlockButton(
                  label: l10n.t(label),
                  icon: icon,
                  size: BlockButtonSize.sm,
                  variant: BlockButtonVariant.secondary,
                  onPressed: () => context.go(path),
                ),
              if (roots.length > _limit)
                BlockButton(
                  label: _expanded
                      ? l10n.t('home.myWork.showFewer')
                      : l10n.t('home.myWork.showAll', {'n': roots.length}),
                  icon: _expanded ? Icons.expand_less : Icons.expand_more,
                  size: BlockButtonSize.sm,
                  variant: BlockButtonVariant.ghost,
                  onPressed: () => setState(() => _expanded = !_expanded),
                ),
            ],
          ),
          for (final root in visible) ...[
            const SizedBox(height: Cobalt.space3),
            MyWorkRootCard(root),
          ],
        ],
      ),
    );
  }
}

/// The earliest date of the unfinished work in [root], itself included; RFC
/// 3339 in UTC, so it sorts as text, and no date comes last.
String _due(MyRoadmapRoot root) {
  final node = root.read.node;
  final own = MyWork.isFinished(node) ? null : node.deadline;
  return [
    if (own case final own? when own.isNotEmpty) own,
    ?node.rollup.earliestDeadline,
    '~',
  ].reduce((a, b) => a.compareTo(b) < 0 ? a : b);
}

/// Ranks roots by urgency before slicing top 3: late/pressed first (earliest
/// date leading), then blocked (waitsOn/blocking), then bookmarked unread
/// updates, then remaining active, then finished.
List<MyRoadmapRoot> _byPriority(
  List<MyRoadmapRoot> roots,
  BookmarksController? bookmarks,
) {
  int rank(MyRoadmapRoot r) {
    final bm = bookmarks?.find(r.read.node.id);
    if (r.pressed || (bm?.late ?? 0) > 0) return 0;
    if (r.blocking.isNotEmpty ||
        r.waitsOn.isNotEmpty ||
        (bm?.blocking.isNotEmpty ?? false) ||
        (bm?.waitsOn.isNotEmpty ?? false)) {
      return 1;
    }
    if ((bm?.unreadCount ?? 0) > 0) return 2;
    if (MyWork.isFinished(r.read.node)) return 4;
    return 3;
  }

  final sorted = [...roots];
  mergeSort(
    sorted,
    compare: (a, b) {
      final ra = rank(a);
      final rb = rank(b);
      if (ra != rb) return ra.compareTo(rb);
      if (ra == 0) return _due(a).compareTo(_due(b));
      if (ra == 2) {
        final ua = bookmarks?.find(a.read.node.id)?.unreadCount ?? 0;
        final ub = bookmarks?.find(b.read.node.id)?.unreadCount ?? 0;
        if (ua != ub) return ub.compareTo(ua);
      }
      return 0;
    },
  );
  return sorted;
}
