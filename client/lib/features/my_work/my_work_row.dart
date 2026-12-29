import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../access/page_access_person.dart';
import '../deadlines/deadline_answer.dart';
import '../deadlines/due.dart';
import '../deadlines/show_task.dart';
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

  /// Where the title starts in a flat list: the gap, the mark and its gap.
  static const textInset = Cobalt.space2 + 10 + Cobalt.space3;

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
                if (node.restricted) ...[
                  const SizedBox(width: Cobalt.space1),
                  const RestrictedMark(),
                ],
                if (node.prd case final link?) ...[
                  const SizedBox(width: Cobalt.space1),
                  PrdLinkMark(link),
                ],
                DeadlineMark(node.agreement),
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
      if (work.daysLeft(node) case final days?)
        DueChip(daysLeft: days, date: node.deadline!),
    ];
  }
}

/// What a task waits on, opened from here: its details have "Ask urgently".
/// One the reader cannot open has its own button, to ask for access.
class MyWorkBlockers extends StatelessWidget {
  const MyWorkBlockers(this.on, {super.key, required this.onReload});

  final List<RoadmapLink> on;
  final Future<void> Function() onReload;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Wrap(
      spacing: Cobalt.space2,
      runSpacing: Cobalt.space2,
      children: [
        for (final l in on)
          if (!l.restricted)
            IntrinsicWidth(
              child: BlockButton(
                label: t('myWork.openBlocker', {'title': l.title}),
                expand: true, // its own width, cut short on a phone
                size: BlockButtonSize.sm,
                variant: BlockButtonVariant.secondary,
                onPressed: () => showTask(context, l.id, onReload: onReload),
              ),
            ),
      ],
    );
  }
}
