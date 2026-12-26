import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_form.dart';
import '../../theme/block_menu_item.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';
import '../../widgets/guarded_action.dart';
import 'project_update_text.dart';

/// One update in the feed: its kind, what it says, who wrote it and when.
class ProjectUpdateCard extends StatelessWidget {
  const ProjectUpdateCard({
    super.key,
    required this.update,
    required this.onEdit,
    required this.onRemove,
    required this.onWrote,
    required this.mayChange,
    this.decision,
  });

  final ProjectUpdate update;
  final Future<void> Function(ProjectUpdate update, String content) onEdit;
  final Future<void> Function(ProjectUpdate update) onRemove;

  /// After a write that succeeded.
  final Future<void> Function() onWrote;

  /// Its author or an admin; the server refuses anyone else.
  final bool mayChange;

  /// Stands at the end of a proposal that nobody decided yet.
  final Widget? decision;

  /// FEAT-03: an agent proposal is decided, not edited; what the system wrote
  /// is a read-only line of history.
  static const _readOnly = {
    'agent_proposal',
    'node_delegated',
    'node_done',
    'node_handed_back',
    'node_deadline',
  };

  Future<void> _edit(BuildContext context) async {
    final t = context.read<Appearance>().t;
    final saved = await showBlockForm(
      context: context,
      title: t('common.edit'),
      confirmLabel: t('common.save'),
      fields: [
        BlockFormField(
          label: t('project.updatePlaceholder'),
          initial: update.content,
          multiline: true,
          required: true,
          maxLength: 5000,
        ),
      ],
      onSubmit: (values) => onEdit(update, values.first.trim()),
    );
    if (saved != null) await onWrote();
  }

  Future<void> _remove(BuildContext context) async {
    final t = context.read<Appearance>().t;
    final sure = await showBlockConfirm(
      context: context,
      title: t('project.deleteUpdate'),
      message: t('project.deleteUpdateConfirm'),
      confirmText: t('common.delete'),
      danger: true,
    );
    if (!sure || !context.mounted) return;
    final done = await guardWrite(
      context,
      () => onRemove(update),
      failedKey: 'write.notDeleted',
    );
    if (done) await onWrote();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final text = Theme.of(context).textTheme;
    final u = update;
    final foot =
        decision ??
        (mayChange && !_readOnly.contains(u.kind)
            ? PopupMenuButton<String>(
                tooltip: t('common.moreActions'),
                onSelected: (value) =>
                    value == 'edit' ? _edit(context) : _remove(context),
                itemBuilder: (_) => [
                  BlockMenuItem(value: 'edit', child: Text(t('common.edit'))),
                  BlockMenuItem(
                    value: 'delete',
                    child: Text(t('common.delete')),
                  ),
                ],
              )
            : null);
    return FieldCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShadeChip(
            label: t('project.updateKind.${u.kind}'),
            tone: ShadeTone.neutral,
          ),
          const SizedBox(height: Cobalt.space2),
          Text(updateText(u.content, t, to: u.toName), style: text.titleMedium),
          Text(
            [
              if (u.committedAt case final at?)
                t('github.committed', {'when': timeAgo('$at', t)}),
              if (u.authorName.isNotEmpty)
                // Its text names whoever made the commit.
                u.content.startsWith('[github ')
                    ? t('github.syncedBy', {'name': u.authorName})
                    : u.authorName,
              timeAgo(u.createdAt, t),
            ].join(' · '),
            style: text.bodySmall,
          ),
          if (foot != null)
            Align(alignment: Alignment.centerRight, child: foot),
        ],
      ),
    );
  }
}
