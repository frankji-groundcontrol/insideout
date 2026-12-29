import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import 'roadmap_band_scaffold.dart';
import 'roadmap_node_card.dart';
import 'roadmap_node_detail.dart';
import 'roadmap_tree.dart';
import 'roadmap_window_layer.dart';

/// Returns the single root node when a project has exactly one root with at
/// least one child, so Canvas keeps it visible as a pinned anchor.
RoadmapNode? loneRootOf(List<RoadmapNode> all) {
  final roots = roadmapRoots(all);
  if (roots.length != 1) return null;
  final r = roots.single;
  return all.any((n) => n.parentId == r.id) ? r : null;
}

int _countDescendants(List<RoadmapNode> all, String rootId) {
  final children = <String, List<String>>{};
  for (final n in all) {
    final p = n.parentId;
    if (p != null) (children[p] ??= []).add(n.id);
  }
  var count = 0;
  final seen = <String>{rootId};
  final stack = <String>[...?children[rootId]];
  while (stack.isNotEmpty) {
    final cur = stack.removeLast();
    if (!seen.add(cur)) continue;
    count++;
    stack.addAll(children[cur] ?? const []);
  }
  return count;
}

/// Compact pinned anchor strip shown above Canvas steps for single-root
/// projects so the implicit root stays visible with status, owner, bookmark,
/// and menu actions reachable.
class RoadmapLoneRootAnchor extends StatelessWidget {
  const RoadmapLoneRootAnchor({
    super.key,
    required this.projectId,
    required this.root,
    required this.all,
    required this.planWriter,
    required this.projectEditor,
    required this.inheritedOwner,
    required this.onReload,
  });

  final String projectId;
  final RoadmapNode root;
  final List<RoadmapNode> all;
  final bool planWriter;
  final bool projectEditor;
  final ({String name, String via})? inheritedOwner;
  final Future<void> Function() onReload;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final palette = Cobalt.of(context);
    final owner = roadmapOwnerLabel(l10n.t, root, inheritedOwner);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, Cobalt.space2),
      child: RoadmapBandScaffold.capped(
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Cobalt.space3,
            vertical: Cobalt.space2,
          ),
          decoration: BoxDecoration(
            color: palette.surfaceRaised,
            border: Border.all(
              color: palette.strokeSubtle,
              width: Cobalt.borderContainer,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: Cobalt.space2,
                  runSpacing: Cobalt.space1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      l10n.t('roadmap.loneRootAnchor').toUpperCase(),
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: palette.fgMuted),
                    ),
                    InkWell(
                      onTap: () =>
                          RoadmapWindowScope.maybeOf(context)?.open(root.id),
                      child: Text(
                        root.title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: palette.fgBrand,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                    ShadeChip(
                      label: l10n.t('roadmap.status.${root.status}'),
                      tone: ShadeChip.fromStatus(root.status),
                    ),
                    if (owner != null)
                      Text(
                        '${l10n.t('roadmap.owner')}: $owner',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              RoadmapNodeMenu(
                projectId: projectId,
                node: root,
                onReload: onReload,
                descendants: _countDescendants(all, root.id),
                planWriter: planWriter,
                parentWritable:
                    root.parentWritable ||
                    roadmapParentWritable(
                      all,
                      root,
                      projectEditor: projectEditor,
                    ),
                inheritedOwner: inheritedOwner,
                moves: roadmapMoves(all, root),
                openedRoot: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
