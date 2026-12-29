import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/field_card.dart';
import '../access/page_access_person.dart';
import 'prd_desk_actions.dart';
import 'prd_editors.dart';
import 'prd_section_conflict.dart';
import 'prd_section_field.dart';
import 'prd_section_tasks.dart';
import 'prd_status_moves.dart';

/// Lock D — left half of the split desk: large type, section cards, not type-rows.
class PrdDeskColumn extends StatelessWidget {
  const PrdDeskColumn({
    super.key,
    required this.prdId,
    required this.prd,
    required this.titleCtrl,
    required this.sectionCtrls,
    required this.onSaveTitle,
    required this.onSnapshot,
    required this.onBuild,
    required this.onStatus,
    this.places = const {},
    this.moving,
    this.mayBuild = true,
    this.drafting = false,
    this.canDecide = true,
    this.canEdit = true,
    this.isAuthor = true,
    this.onAccess,
    this.onMove,
    this.onDelete,
    this.onCoach,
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
  final VoidCallback onSaveTitle;
  final VoidCallback onSnapshot;
  final VoidCallback onBuild;
  final ValueChanged<String> onStatus;

  /// The status on its way to the server.
  final String? moving;

  /// Marks the title and each section, so the page can scroll to one.
  final Map<String, GlobalKey> places;

  final bool mayBuild;
  final bool drafting;

  /// False when the viewer is known not to be a workspace admin: the page then
  /// withholds Approve and Reject, which the server would refuse.
  final bool canDecide;

  /// False for someone who may only read the PRD.
  final bool canEdit;

  /// Sending for review and saving a revision are the author's.
  final bool isAuthor;

  /// Opens who can open the PRD; null for someone who may not change that.
  final VoidCallback? onAccess;

  /// Null for someone who is neither its author nor a workspace admin.
  final VoidCallback? onMove;
  final VoidCallback? onDelete;

  /// Opens the coach; null for someone who may only read.
  final VoidCallback? onCoach;

  /// The roadmap tasks linked to the PRD's sections.
  final List<PrdTask> tasks;

  /// The section to scroll to when the page opens.
  final String? openAt;

  /// The other version of the title and of each section changed while it was being edited here.
  final Map<String, String> conflicts;
  final ValueChanged<String>? onUseOther;
  final ValueChanged<String>? onKeepMine;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
        // Every section is built, so the page can open at any of them.
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            Cobalt.space6,
            MediaQuery.paddingOf(context).top +
                AppScaffold.utilityHeight +
                Cobalt.space2,
            Cobalt.space6,
            ProductDock.clearance,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ..._heading(context),
              const SizedBox(height: Cobalt.space6),
              ..._version(context),
              // The server empties it when the PRD goes to review again.
              if (prd?.reviewNote case final why? when why.isNotEmpty) ...[
                const SizedBox(height: Cobalt.space3),
                BlockBanner(
                  message: l10n.t('prd.rejectedWhy', {'reason': why}),
                ),
              ],
              const SizedBox(height: Cobalt.space4),
              DeskActions(
                prdId: prdId,
                status: prd?.status,
                onSnapshot: onSnapshot,
                onBuild: onBuild,
                mayBuild: mayBuild,
                drafting: drafting,
                isAuthor: isAuthor,
                onAccess: onAccess,
                onMove: onMove,
                onDelete: onDelete,
              ),
              for (final note in [
                if (prd?.status == 'reviewing') 'prd.inReviewNote',
                if (mayBuild && prd?.status != 'approved') 'prd.buildLater',
                if (!canEdit) 'access.readOnly',
              ])
                Padding(
                  padding: const EdgeInsets.only(top: Cobalt.space3),
                  child: Text(l10n.t(note), style: theme.textTheme.bodySmall),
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

  /// The page's name, the PRD's title, and where its status can go next.
  List<Widget> _heading(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // On a phone the heading drops to headlineLarge (a 52px "REQUIREMENTS"
    // broke mid-word) and the status buttons go under the title field instead
    // of squeezing it to a sliver.
    final narrow = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow;
    final title = Column(
      key: places[PrdEditors.titleKey],
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The field's own inset would set the title right of the headings.
        Transform.translate(
          offset: const Offset(-FlatEditor.inset, 0),
          child: FlatEditor(
            controller: titleCtrl,
            style: text.headlineLarge!,
            label: context.watch<Appearance>().t('prd.titleName'),
            maxLines: null,
            readOnly: !canEdit,
            onSubmitted: (_) => onSaveTitle(),
          ),
        ),
        ?_conflict(PrdEditors.titleKey),
      ],
    );
    final moves = PrdStatusMoves.of(
      prd?.status,
      canDecide: canDecide,
      isAuthor: isAuthor,
      moving: moving,
      onStatus: onStatus,
      texts: sectionCtrls.values,
      onCoach: onCoach,
    );
    return [
      Text(
        context.watch<Appearance>().t('prd.pageTitle').toUpperCase(),
        style: narrow ? text.headlineLarge : text.displaySmall,
      ),
      const SizedBox(height: Cobalt.space6),
      if (narrow) ...[
        title,
        const SizedBox(height: Cobalt.space2),
        ?moves,
      ] else
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: title),
            if (moves != null) ...[
              const SizedBox(width: Cobalt.space3),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: moves,
              ),
            ],
          ],
        ),
    ];
  }

  List<Widget> _version(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final text = Theme.of(context).textTheme;
    final status = prd?.status ?? 'draft';
    return [
      Text(l10n.t('prd.workingVersion'), style: text.titleMedium),
      Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: Cobalt.space10,
          height: Cobalt.space1,
          margin: const EdgeInsets.only(
            top: Cobalt.space2,
            bottom: Cobalt.space3,
          ),
          color: Cobalt.of(context).brand,
        ),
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
              '${l10n.t('prd.revisionN', {'n': prd?.currentRevision ?? 0})} · ${timeAgo(prd?.updatedAt ?? '', l10n.t)}',
              style: text.bodySmall,
            ),
          ),
        ],
      ),
    ];
  }

  /// The choice between two versions of [key]; null where there is none.
  Widget? _conflict(String key) => switch (conflicts[key]) {
    null => null,
    final other => PrdSectionConflict(
      // The place itself, for it stands under text that may be screens long.
      key: key == PrdEditors.titleKey ? null : places[key],
      other: other,
      onUse: () => onUseOther?.call(key),
      onKeep: () => onKeepMine?.call(key),
    ),
  };

  Widget _section(BuildContext context, String key) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space4),
      child: FieldCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              key: conflicts.containsKey(key) ? null : places[key],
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
              label: l10n.t('prd.sections.$key'),
              hint: l10n.t('prd.sectionHint.$key'),
              minLines: 3,
              maxLines: null,
              markdown: true,
              readOnly: !canEdit,
            ),
            ?_conflict(key),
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
