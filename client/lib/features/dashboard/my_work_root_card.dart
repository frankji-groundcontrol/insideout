import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';
import '../deadlines/due.dart';
import '../project/roadmap_glance_lines.dart';

/// One root of "My work": its title and path, its Now items with their
/// pressure, and what it waits on and blocks. A tap opens it on Progress.
class MyWorkRootCard extends StatelessWidget {
  const MyWorkRootCard(this.root, {super.key});

  final MyRoadmapRoot root;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final e = root.read;
    final small = theme.textTheme.bodySmall;
    final days = e.node.daysLeft;
    // The project root opens the project roadmap; any other its own tree.
    final at = e.node.parentId == null ? '' : '/${e.node.id}';
    return FieldCard(
      padding: const EdgeInsets.all(Cobalt.space4),
      onTap: () => context.go('/projects/${e.projectId}/roadmap$at'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(e.node.title, style: theme.textTheme.titleMedium),
              ),
              // Late itself, then late inside, then due within the week.
              if (days != null && (days < 0 || (days <= 7 && root.late == 0)))
                DueChip(daysLeft: days, date: e.node.deadline!)
              else if (root.late > 0)
                ShadeChip(
                  label: l10n.t('myWork.lateInside', {'n': root.late}),
                  tone: ShadeTone.danger,
                ),
              const SizedBox(width: Cobalt.space2),
              ShadeChip(
                label: l10n.t('roadmap.status.${e.node.status}'),
                tone: ShadeChip.fromStatus(e.node.status),
              ),
            ],
          ),
          const SizedBox(height: Cobalt.space2),
          Text(
            [e.projectName, ...e.ancestors.map((a) => a.title)].join(' › '),
            style: small,
          ),
          // A delegated leaf counts itself, so a roll-up says nothing about
          // it. shortcut: the mine read carries no child count, so a branch
          // over one leaf hides it too; add one if needed.
          if (e.node.rollup.leaves > 1)
            Text(
              l10n.t('roadmap.rollup', {
                'done': e.node.rollup.done,
                'leaves': e.node.rollup.leaves,
                'validated': e.node.rollup.validated,
              }),
              style: small,
            ),
          RoadmapGlanceLines(
            // The title above is the task itself.
            now: root.now.where((i) => i.id != e.node.id).toList(),
            waitsOn: root.waitsOn,
            blocking: root.blocking,
          ),
        ],
      ),
    );
  }
}
