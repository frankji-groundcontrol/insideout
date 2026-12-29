import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';
import '../access/page_access_person.dart';
import '../deadlines/deadline_answer.dart';
import 'roadmap_node_detail.dart';
import 'roadmap_prd_link.dart';
import 'roadmap_step_link.dart';
import 'roadmap_window_layer.dart';

/// One step on the Canvas: a block as tall as its content, with the status,
/// title, owner, roll-up, how many items it holds, the deadline and pressure,
/// and what it waits on out of view. Clicking a branch opens straight into its
/// subtree; clicking a leaf opens its window (branches also offer "Open in
/// window" in the menu).
class RoadmapStepBox extends StatelessWidget {
  const RoadmapStepBox({
    super.key,
    required this.projectId,
    required this.node,
    this.inside = 0,
    this.waitsOn = const [],
    this.inheritedOwner,
    this.menu,
  });

  static const width = 248.0;

  final String projectId;
  final RoadmapNode node;

  /// How many nodes sit below this step.
  final int inside;

  /// Titles of what this step's work waits on outside every shown step.
  final List<String> waitsOn;
  final ({String name, String via})? inheritedOwner;

  /// The node menu, for the edit, link and delete actions.
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final owner = roadmapOwnerLabel(t, node, inheritedOwner);
    final rollup = node.rollup;
    final pressure = node.pressure == null || node.pressure == 'normal'
        ? ''
        : ' · ${t('roadmap.pressure.${node.pressure}')}';
    Text line(String text) =>
        Text(text, style: small, maxLines: 1, overflow: TextOverflow.ellipsis);
    return SizedBox(
      width: width,
      child: FieldCard(
        // Single click opens the node window immediately (0ms lag); branches
        // expose an explicit chevron button to drill into their subtree.
        onTap: () => RoadmapWindowScope.maybeOf(context)?.tap(node.id),
        padding: const EdgeInsets.fromLTRB(
          Cobalt.space3,
          Cobalt.space2,
          // Clear of the link handle, which covers half its width.
          Cobalt.space2 + RoadmapLinkHandle.size / 2,
          Cobalt.space3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Cobalt.space1,
          children: [
            Row(
              children: [
                Flexible(
                  child: ShadeChip(
                    label: t('roadmap.status.${node.status}'),
                    tone: ShadeChip.fromStatus(node.status),
                  ),
                ),
                if (node.restricted) ...[
                  const SizedBox(width: Cobalt.space1),
                  const RestrictedMark(),
                ],
                if (node.prd case final link?) ...[
                  const SizedBox(width: Cobalt.space1),
                  PrdLinkMark(link),
                ],
                DeadlineMark(node.agreement),
                const Spacer(),
                if (inside > 0)
                  Semantics(
                    container: true,
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: t('roadmap.openTree'),
                      icon: Icon(
                        Icons.chevron_right,
                        size: 20,
                        color: Cobalt.of(context).fgBrand,
                      ),
                      onPressed: () =>
                          RoadmapWindowScope.maybeOf(context)?.drill(node.id),
                    ),
                  ),
                Semantics(
                  container: true,
                  child: SizedBox.square(
                    dimension: Cobalt.controlHeightDense,
                    child: menu,
                  ),
                ),
              ],
            ),
            Text(
              node.title,
              style: theme.textTheme.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (owner != null) line('${t('roadmap.owner')}: $owner'),
            if (inside > 0 && rollup.leaves > 0)
              line(
                t('roadmap.rollupShort', {
                  'done': rollup.done,
                  'leaves': rollup.leaves,
                }),
              ),
            if (inside > 0)
              line(
                inside == 1
                    ? t('roadmap.itemsInsideOne')
                    : t('roadmap.itemsInside', {'n': inside}),
              ),
            if (waitsOn.isNotEmpty)
              line(t('roadmap.waitsOn', {'titles': waitsOn.join(', ')})),
            if (node.deadline != null)
              Padding(
                padding: const EdgeInsets.only(top: Cobalt.space1),
                child: ShadeChip(
                  label: '${isoDate(node.deadline!)}$pressure',
                  tone:
                      node.pressure == 'overdue' || node.pressure == 'high_risk'
                      ? ShadeTone.danger
                      : ShadeTone.neutral,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
