import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import 'text_diff.dart';

/// The text of a PRD at one moment. [title] is null for a revision from before
/// titles were kept.
typedef PrdText = ({String name, String? title, Map<String, String> sections});

/// What changed from [before] to [after], section by section. Give it a key of
/// the two: it compares once.
class PrdTextDiff extends StatefulWidget {
  const PrdTextDiff({super.key, required this.before, required this.after});

  final PrdText before;
  final PrdText after;

  @override
  State<PrdTextDiff> createState() => _PrdTextDiffState();
}

class _PrdTextDiffState extends State<PrdTextDiff> {
  /// By the key of the section's name.
  late final Map<String, TextDiff> changes = {
    if ((widget.before.title, widget.after.title) case (
      final before?,
      final after?,
    ) when before != after)
      'prd.titleName': diffText(before, after),
    for (final key in prdSectionKeys)
      if ((widget.before.sections[key] ?? '', widget.after.sections[key] ?? '')
          case (final before, final after) when before != after)
        'prd.sections.$key': diffText(before, after),
  };

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    final same = [
      for (final key in prdSectionKeys)
        if (!changes.containsKey('prd.sections.$key')) t('prd.sections.$key'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t('prd.diffFromTo', {
            'from': widget.before.name,
            'to': widget.after.name,
          }),
          style: theme.textTheme.bodySmall,
        ),
        for (final MapEntry(key: name, value: diff) in changes.entries) ...[
          const SizedBox(height: Cobalt.space4),
          Semantics(
            header: true,
            child: Text(t(name), style: theme.textTheme.titleSmall),
          ),
          if (diff.rough)
            Text(t('prd.diffRough'), style: theme.textTheme.bodySmall),
          for (final block in diff.blocks) ...[
            const SizedBox(height: Cobalt.space2),
            block.kind == DiffKind.same ? _Same(block) : _Changed(block),
          ],
        ],
        const SizedBox(height: Cobalt.space4),
        Text(
          changes.isEmpty
              ? t('prd.diffNone')
              : same.isEmpty
              ? ''
              : t('prd.diffUnchanged', {'sections': same.join(', ')}),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Lines without a change: enough of them to see where the change is.
class _Same extends StatelessWidget {
  const _Same(this.block);

  final DiffBlock block;

  @override
  Widget build(BuildContext context) {
    final lines = block.text.split('\n');
    final hidden = lines.length - 4;
    final shown = hidden < 2
        ? lines
        : [
            ...lines.take(2),
            context.watch<Appearance>().t('prd.diffSame', {'n': hidden}),
            ...lines.skip(lines.length - 2),
          ];
    if (block.text.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: Cobalt.space4),
      child: Text(
        shown.join('\n'),
        style: Theme.of(
          context,
        ).textTheme.bodyMedium!.copyWith(color: Cobalt.of(context).fgMuted),
      ),
    );
  }
}

/// Removed or added lines. The sign and the word say which, and the changed
/// words are struck through or underlined: nothing hangs on a colour.
class _Changed extends StatelessWidget {
  const _Changed(this.block);

  final DiffBlock block;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final text = Theme.of(context).textTheme;
    final palette = Cobalt.of(context);
    final removed = block.kind == DiffKind.removed;
    final what = t(removed ? 'prd.diffRemoved' : 'prd.diffAdded');
    final words = block.changedWords;
    final mark = TextStyle(
      backgroundColor: palette.brandSubtle,
      decoration: removed
          ? TextDecoration.lineThrough
          : TextDecoration.underline,
      decorationThickness: 2,
    );
    return Semantics(
      container: true,
      label: block.whole || words.isEmpty
          ? t('prd.diffWhole', {'what': what, 'text': block.text})
          : t('prd.diffWords', {
              'what': what,
              'words': words,
              'text': block.text,
            }),
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.only(left: Cobalt.space3),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: removed ? palette.fgMuted : palette.brand,
                width: Cobalt.space1,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${removed ? '−' : '+'} $what', style: text.labelMedium),
              Text.rich(
                TextSpan(
                  children: [
                    for (final part in block.parts)
                      TextSpan(
                        text: part.text,
                        style: part.marked ? mark : null,
                      ),
                  ],
                ),
                style: text.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
