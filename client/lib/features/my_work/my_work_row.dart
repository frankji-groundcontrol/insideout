import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../access/page_access_person.dart';
import '../project/roadmap_prd_link.dart';
import 'my_work_data.dart';

/// One task as a line: the arrow that unfolds it, its title, state and due
/// date. A tap on the line opens the task's details.
class MyWorkRow extends StatelessWidget {
  const MyWorkRow({
    super.key,
    required this.work,
    required this.node,
    required this.selected,
    required this.onOpen,
    this.depth,
    this.open = false,
    this.onToggle,
    this.note,
  });

  final MyWork work;
  final RoadmapNode node;
  final bool selected;
  final VoidCallback onOpen;

  /// How deep in the tree; null in a flat list, which has no arrows.
  final int? depth;

  /// Unfolded, and the arrow's action; null for a task with no sub-tasks.
  final bool open;
  final VoidCallback? onToggle;

  /// The second line's ending: where the task sits, or what it waits on.
  final String? note;

  /// Deeper levels stop moving right, so a phone keeps room for the title.
  static const _maxIndent = 6;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final phone = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow;
    final chips = _chips(t);
    final owner = node.ownerId == work.userId ? '' : node.ownerName;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? palette.surfaceSunken : Colors.transparent,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: EdgeInsets.only(
              left:
                  (depth ?? 0).clamp(0, _maxIndent) *
                  (phone ? Cobalt.space3 : Cobalt.space6),
              right: Cobalt.space2,
              top: Cobalt.space1,
              bottom: Cobalt.space1,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: depth == null ? Cobalt.space2 : 48,
                  height: 48,
                  child: onToggle == null
                      ? null
                      : IconButton(
                          tooltip: t(open ? 'myWork.fold' : 'myWork.unfold', {
                            'title': node.title,
                          }),
                          onPressed: onToggle,
                          icon: Icon(
                            open ? Icons.expand_more : Icons.chevron_right,
                          ),
                        ),
                ),
                ShadeMark(status: node.status),
                const SizedBox(width: Cobalt.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        node.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: MyWork.isFinished(node)
                              ? palette.fgMuted
                              : null,
                        ),
                      ),
                      Text(
                        [
                          t('roadmap.status.${node.status}'),
                          if (owner.isNotEmpty) owner,
                          ?note,
                        ].join(' · '),
                        style: theme.textTheme.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (phone && chips.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: Cobalt.space1),
                          child: Wrap(
                            spacing: Cobalt.space2,
                            runSpacing: Cobalt.space1,
                            children: chips,
                          ),
                        ),
                    ],
                  ),
                ),
                if (node.restricted) const RestrictedMark(),
                if (node.prd case final link?) PrdLinkMark(link),
                if (!phone)
                  for (final chip in chips) ...[
                    const SizedBox(width: Cobalt.space2),
                    chip,
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _chips(TFn t) {
    final group = work.dueGroup(node);
    // Folded, a branch still says that something inside it is late.
    final inside = open || onToggle == null
        ? 0
        : work.lateWithin(node) - (group == DueGroup.late ? 1 : 0);
    return [
      if (onToggle != null)
        ShadeChip(
          label: t('roadmap.rollupShort', {
            'done': node.rollup.done,
            'leaves': node.rollup.leaves,
          }),
          tone: ShadeTone.neutral,
        ),
      if (inside > 0)
        ShadeChip(
          label: t('myWork.lateInside', {'n': inside}),
          tone: ShadeTone.danger,
        ),
      if (group != DueGroup.none)
        ShadeChip(
          label: _due(t),
          tone: group == DueGroup.late || group == DueGroup.soon
              ? ShadeTone.danger
              : ShadeTone.neutral,
        ),
    ];
  }

  String _due(TFn t) => switch (work.daysLeft(node)!) {
    -1 => t('myWork.lateOne'),
    final d when d < 0 => t('myWork.late', {'n': -d}),
    0 => t('myWork.dueToday'),
    1 => t('myWork.dueTomorrow'),
    _ => t('myWork.due', {'date': isoDate(node.deadline!)}),
  };
}
