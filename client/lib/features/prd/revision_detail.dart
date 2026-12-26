import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_field.dart';
import '../../theme/cobalt.dart';
import '../../widgets/rich_markdown.dart';
import 'text_diff_view.dart';

/// The chosen revision: compared with the one before it, with any other or with
/// the text now, or just its text.
class RevisionDetail extends StatefulWidget {
  const RevisionDetail({
    super.key,
    required this.revisions,
    required this.selected,
    this.prd,
    this.readFirst = false,
    this.onRestore,
  });

  /// Newest first.
  final List<PrdRevision> revisions;
  final PrdRevision selected;

  /// The PRD with its text now, once it is known.
  final Prd? prd;

  /// Opens with the text instead of the comparison.
  final bool readFirst;
  final ValueChanged<PrdRevision>? onRestore;

  @override
  State<RevisionDetail> createState() => _RevisionDetailState();
}

const _text = 'text', _now = 'now';

class _RevisionDetailState extends State<RevisionDetail> {
  /// [_text], [_now], or the id of a revision; null is the one before.
  late String? against = widget.readFirst ? _text : null;

  @override
  void didUpdateWidget(RevisionDetail old) {
    super.didUpdateWidget(old);
    if (old.selected.id != widget.selected.id &&
        against != _text &&
        against != _now) {
      against = null;
    }
  }

  PrdText _of(PrdRevision r) => (
    name: context.read<Appearance>().t('prd.revisionN', {'n': r.revision}),
    title: r.title,
    sections: r.sections,
  );

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final selected = widget.selected;
    final prd = widget.prd;
    final before = widget.revisions
        .where((r) => r.revision < selected.revision)
        .firstOrNull;
    final chosen = against == _now && prd == null
        ? _text
        : against ?? before?.id ?? _text;
    final other = widget.revisions.where((r) => r.id == chosen).firstOrNull;
    final isNow = prd != null && isTextOf(prd, selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: Cobalt.space3,
          runSpacing: Cobalt.space3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: BlockSelect<String>(
                key: const Key('revision-against'),
                value: chosen,
                options: [
                  if (prd != null) (value: _now, label: t('prd.compareNow')),
                  for (final r in widget.revisions)
                    if (r.id != selected.id)
                      (
                        value: r.id,
                        label: t('prd.compareRevision', {'n': r.revision}),
                      ),
                  (value: _text, label: t('prd.readOnly')),
                ],
                onChanged: (v) => setState(() => against = v),
              ),
            ),
            if (isNow)
              Text(
                t('prd.restoreIsNow'),
                style: Theme.of(context).textTheme.bodySmall,
              )
            else if (widget.onRestore case final restore? when prd != null)
              BlockButton(
                key: const Key('revision-restore'),
                label: t('prd.restore'),
                icon: Icons.restore,
                variant: BlockButtonVariant.secondary,
                onPressed: () => restore(selected),
              ),
          ],
        ),
        const SizedBox(height: Cobalt.space4),
        if (chosen == _now)
          PrdTextDiff(
            key: ValueKey((selected.id, prd!.updatedAt)),
            before: _of(selected),
            after: (
              name: t('prd.textNow'),
              title: prd.title,
              sections: prd.sections,
            ),
          )
        else if (other == null)
          ..._textOf(context, selected)
        else if (other.revision < selected.revision)
          PrdTextDiff(
            key: ValueKey((other.id, selected.id)),
            before: _of(other),
            after: _of(selected),
          )
        else
          PrdTextDiff(
            key: ValueKey((selected.id, other.id)),
            before: _of(selected),
            after: _of(other),
          ),
      ],
    );
  }
}

/// Whether [prd] says what [revision] says, so restoring changes nothing.
bool isTextOf(Prd prd, PrdRevision revision) =>
    (revision.title ?? prd.title) == prd.title &&
    prdSectionKeys.every(
      (key) => (prd.sections[key] ?? '') == (revision.sections[key] ?? ''),
    );

List<Widget> _textOf(BuildContext context, PrdRevision revision) {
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
