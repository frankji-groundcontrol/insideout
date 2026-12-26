import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../my_work/my_work_data.dart';
import 'my_work_root_card.dart';

/// One GET /roadmap/mine for all workspaces. Count all roots needing
/// attention even when the preview is collapsed.
class MyWorkSection extends StatefulWidget {
  const MyWorkSection({super.key, this.onPressedCount});

  /// Called once with how many roots have overdue or high-risk Now work, or
  /// with null when the read failed: the page then says so and offers a retry.
  final ValueChanged<int?>? onPressedCount;

  @override
  State<MyWorkSection> createState() => _MyWorkSectionState();
}

class _MyWorkSectionState extends State<MyWorkSection> {
  late final Future<List<MyRoadmapRoot>> _future;

  @override
  void initState() {
    super.initState();
    // A failed read leaves the rest of the landing as it is.
    _future = context
        .read<Session>()
        .api
        .listMyRoadmap()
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
    final roots = _byPriority(widget.roots);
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

/// Keep the server's order within each group. A late child takes priority
/// even if its parent is already marked done.
List<MyRoadmapRoot> _byPriority(List<MyRoadmapRoot> roots) {
  final pressed = <MyRoadmapRoot>[];
  final active = <MyRoadmapRoot>[];
  final done = <MyRoadmapRoot>[];
  for (final root in roots) {
    if (root.pressed) {
      pressed.add(root);
    } else if (MyWork.isFinished(root.read.node)) {
      done.add(root);
    } else {
      active.add(root);
    }
  }
  return [...pressed, ...active, ...done];
}
