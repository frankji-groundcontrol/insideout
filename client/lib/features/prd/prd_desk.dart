import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/product_dock.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';
import '../access/page_access_person.dart';
import 'prd_desk_actions.dart';
import 'prd_section_conflict.dart';
import 'prd_section_field.dart';
import 'prd_section_tasks.dart';

/// Lock D — left half of the split desk: large type, section cards, not type-rows.
class PrdDeskColumn extends StatelessWidget {
  const PrdDeskColumn({
    super.key,
    required this.prdId,
    required this.prd,
    required this.titleCtrl,
    required this.sectionCtrls,
    required this.onSave,
    required this.onSaveTitle,
    required this.onRequestReview,
    required this.onSnapshot,
    required this.onBuild,
    required this.onStatus,
    this.canDecide = true,
    this.canEdit = true,
    this.isAuthor = true,
    this.onAccess,
    this.tasks = const [],
    this.openAt,
    this.conflicts = const {},
    this.onUseOther,
    this.onKeepMine,
  });

  final String prdId;
  final Prd? prd;
  final TextEditingController titleCtrl;
  final Map<String, TextEditingController> sectionCtrls;
  final VoidCallback onSave;
  final VoidCallback onSaveTitle;
  final VoidCallback onRequestReview;
  final VoidCallback onSnapshot;
  final VoidCallback onBuild;
  final ValueChanged<String> onStatus;

  /// False when the viewer is known not to be a workspace admin: the status
  /// menu then withholds Approved and Rejected, which the server would refuse.
  final bool canDecide;

  /// False for someone who may only read the PRD.
  final bool canEdit;

  /// Sending for review and saving a revision are the author's.
  final bool isAuthor;

  /// Opens who can open the PRD; null for someone who may not change that.
  final VoidCallback? onAccess;

  /// The roadmap tasks linked to the PRD's sections.
  final List<PrdTask> tasks;

  /// The section to scroll to when the page opens.
  final String? openAt;

  /// The other version of each section changed while it was being edited here.
  final Map<String, String> conflicts;
  final ValueChanged<String>? onUseOther;
  final ValueChanged<String>? onKeepMine;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final status = prd?.status ?? 'draft';
    // On a phone the heading drops to headlineLarge (a 52px "REQUIREMENTS"
    // broke mid-word) and the review button goes under the title field
    // instead of squeezing it to a sliver.
    final narrow = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow;
    final titleField = FlatEditor(
      controller: titleCtrl,
      style: theme.textTheme.headlineLarge!,
      maxLines: 1,
      readOnly: !canEdit,
      onSubmitted: (_) => onSaveTitle(),
    );
    final review = !isAuthor
        ? null
        : BlockButton(
            label: status == 'draft'
                ? l10n.t('prd.next.requestReview')
                : l10n.t('prd.requestReview'),
            icon: Icons.arrow_forward,
            onPressed: status == 'draft' ? onRequestReview : null,
          );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
        // Every section is built, so the page can open at any of them.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            Cobalt.space6,
            64,
            Cobalt.space6,
            ProductDock.clearance,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.t('prd.pageTitle').toUpperCase(),
                style: narrow
                    ? theme.textTheme.headlineLarge
                    : theme.textTheme.displaySmall,
              ),
              const SizedBox(height: Cobalt.space6),
              if (narrow)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleField,
                    const SizedBox(height: Cobalt.space2),
                    ?review,
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: titleField),
                    const SizedBox(width: Cobalt.space3),
                    ?review,
                  ],
                ),
              const SizedBox(height: Cobalt.space6),
              Text(
                l10n.t('prd.workingVersion'),
                style: theme.textTheme.titleMedium,
              ),
              Container(
                width: Cobalt.space10,
                height: Cobalt.space1,
                margin: const EdgeInsets.only(
                  top: Cobalt.space2,
                  bottom: Cobalt.space3,
                ),
                color: palette.brand,
              ),
              Row(
                children: [
                  ShadeChip(
                    label: l10n.t('prd.status.$status'),
                    tone: _statusTone(status),
                  ),
                  const SizedBox(width: Cobalt.space3),
                  if (prd?.restricted == true) ...[
                    const RestrictedMark(),
                    const SizedBox(width: Cobalt.space2),
                  ],
                  Expanded(
                    child: Text(
                      'v${prd?.currentRevision ?? 0} · ${timeAgo(prd?.updatedAt ?? '', l10n.t)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Cobalt.space4),
              DeskActions(
                prdId: prdId,
                status: prd?.status,
                onSave: onSave,
                onSnapshot: onSnapshot,
                onBuild: onBuild,
                onStatus: onStatus,
                canDecide: canDecide,
                canEdit: canEdit,
                isAuthor: isAuthor,
                onAccess: onAccess,
              ),
              if (!canEdit)
                Padding(
                  padding: const EdgeInsets.only(top: Cobalt.space3),
                  child: Text(
                    l10n.t('access.readOnly'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: Cobalt.space6),
              for (final key in prdSectionKeys)
                ScrollHere(here: key == openAt, child: _section(context, key)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String key) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final other = conflicts[key];
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space4),
      child: FieldCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t('prd.sections.$key'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: Cobalt.space2),
            Divider(
              height: Cobalt.borderDivider,
              thickness: Cobalt.borderDivider,
              color: Cobalt.of(context).strokeSubtle,
            ),
            const SizedBox(height: Cobalt.space2),
            FlatEditor(
              controller: sectionCtrls[key],
              style: theme.textTheme.bodyLarge!,
              hint: l10n.t('prd.sectionHint.$key'),
              minLines: 3,
              maxLines: null,
              markdown: true,
              readOnly: !canEdit,
            ),
            if (other != null)
              PrdSectionConflict(
                other: other,
                onUse: () => onUseOther?.call(key),
                onKeep: () => onKeepMine?.call(key),
              ),
            PrdSectionTasks([
              for (final task in tasks)
                if (task.section == key) task,
            ]),
          ],
        ),
      ),
    );
  }
}

ShadeTone _statusTone(String status) => switch (status) {
  'approved' => ShadeTone.done,
  'reviewing' => ShadeTone.progress,
  'rejected' => ShadeTone.danger,
  _ => ShadeTone.pending,
};
