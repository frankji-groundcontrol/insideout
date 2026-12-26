import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/product_dock.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_focus.dart';
import '../../theme/cobalt.dart';
import '../../widgets/rich_markdown.dart';
import '../../widgets/whole_scroll.dart';

class RevisionsTable extends StatelessWidget {
  const RevisionsTable({
    super.key,
    this.title,
    required this.revisions,
    required this.selected,
    required this.onSelect,
    required this.onSnapshot,
  });

  /// The PRD's, once it is known.
  final String? title;
  final List<PrdRevision> revisions;
  final PrdRevision selected;
  final ValueChanged<int> onSelect;
  final VoidCallback? onSnapshot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final palette = Cobalt.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Cobalt.space6,
            Cobalt.space4,
            Cobalt.space6,
            ProductDock.clearance,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title ?? '',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (onSnapshot != null)
                    BlockButton(
                      key: const Key('revisions-snapshot'),
                      label: l10n.t('prd.snapshotRevision'),
                      icon: Icons.add,
                      size: BlockButtonSize.sm,
                      onPressed: onSnapshot,
                    ),
                ],
              ),
              const SizedBox(height: Cobalt.space3),
              Divider(
                height: Cobalt.borderContainer,
                thickness: Cobalt.borderContainer,
                color: palette.brand,
              ),
              const SizedBox(height: Cobalt.space3),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final rows = [
                      for (final r in revisions)
                        _RevisionRow(
                          revision: r,
                          selected: r.id == selected.id,
                          onTap: () => onSelect(r.revision),
                        ),
                    ];
                    final detail = _detailChildren(context, selected);
                    // Below the narrow breakpoint a 320px sidebar would leave
                    // the detail column a sliver, so the table stacks.
                    if (box.maxWidth < Cobalt.bpNarrow) {
                      return WholeScroll(
                        padding: const EdgeInsets.only(bottom: Cobalt.space6),
                        children: [
                          ...rows,
                          const SizedBox(height: Cobalt.space4),
                          Divider(
                            height: Cobalt.borderContainer,
                            thickness: Cobalt.borderContainer,
                            color: palette.brand,
                          ),
                          const SizedBox(height: Cobalt.space4),
                          ...detail,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 320, child: ListView(children: rows)),
                        VerticalDivider(
                          width: Cobalt.borderDivider,
                          thickness: Cobalt.borderDivider,
                          color: palette.strokeSubtle,
                        ),
                        Expanded(
                          child: WholeScroll(
                            padding: const EdgeInsets.fromLTRB(
                              Cobalt.space6,
                              0,
                              Cobalt.space6,
                              Cobalt.space6,
                            ),
                            children: detail,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of the snapshot table — hover tints, selection carries a 4px
/// cobalt edge. Flat by design: a stack of cast blocks would read as cards,
/// not as a table. Tab reaches it and Enter picks it.
class _RevisionRow extends StatefulWidget {
  const _RevisionRow({
    required this.revision,
    required this.selected,
    required this.onTap,
  });

  final PrdRevision revision;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_RevisionRow> createState() => _RevisionRowState();
}

class _RevisionRowState extends State<_RevisionRow> {
  var hover = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final r = widget.revision;
    final bg = widget.selected
        ? palette.brandSubtle
        : hover
        ? palette.surfaceSunken
        : Colors.transparent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hover = true),
      onExit: (_) => setState(() => hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Semantics(
          button: true,
          selected: widget.selected,
          child: Container(
            key: const Key('revision-row'),
            // Room for the focus ring: outside the row the list cuts it off.
            padding: const EdgeInsets.all(Cobalt.space1),
            decoration: BoxDecoration(
              color: bg,
              // The 4px left edge is always laid out (transparent when not
              // selected) so picking a row never shifts the table.
              border: Border(
                left: BorderSide(
                  color: widget.selected ? palette.brand : Colors.transparent,
                  width: Cobalt.space1,
                ),
                bottom: BorderSide(
                  color: palette.strokeSubtle,
                  width: Cobalt.borderDivider,
                ),
              ),
            ),
            child: BlockFocus(
              onActivate: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.all(Cobalt.space2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.t('prd.revisionN', {'n': r.revision}),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: Cobalt.space1),
                    if (r.note?.isNotEmpty == true)
                      Text(
                        _noteText(l10n, r.note!),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    Text(
                      [
                        if (r.createdByName.isNotEmpty) r.createdByName,
                        timeAgo(r.createdAt, l10n.t),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The server notes a committed version as `commit: <name>` (prd_commits.go).
String _noteText(Appearance l10n, String note) => note.startsWith('commit: ')
    ? l10n.t('prd.revisionCommit', {'name': note.substring(8)})
    : note;

/// The selected revision's section bodies, shared by the wide split (its own
/// scroll column) and the narrow stack (appended under the row list).
List<Widget> _detailChildren(BuildContext context, PrdRevision revision) {
  final l10n = context.watch<Appearance>();
  final theme = Theme.of(context);
  final palette = Cobalt.of(context);
  return [
    for (var i = 0; i < prdSectionKeys.length; i++) ...[
      Text(
        l10n.t('prd.sections.${prdSectionKeys[i]}'),
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: Cobalt.space1),
      RichMarkdown(
        revision.sections[prdSectionKeys[i]]?.isNotEmpty == true
            ? revision.sections[prdSectionKeys[i]]!
            : '—',
        style: theme.textTheme.bodyMedium!,
      ),
      if (i < prdSectionKeys.length - 1) ...[
        const SizedBox(height: Cobalt.space4),
        Divider(
          height: Cobalt.borderDivider,
          thickness: Cobalt.borderDivider,
          color: palette.strokeSubtle,
        ),
        const SizedBox(height: Cobalt.space4),
      ],
    ],
  ];
}
