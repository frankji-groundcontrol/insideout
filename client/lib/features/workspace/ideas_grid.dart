import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_field.dart';
import '../../theme/cobalt.dart';
import 'idea_poster.dart';

/// Up to this many ideas are found by eye.
const _searchFrom = 6;

enum _Show { all, open, converted }

/// The posters in one to three columns; a wall of more than [_searchFrom] gets
/// a search over title and text, and a switch between open and converted.
class IdeasGrid extends StatefulWidget {
  const IdeasGrid({
    super.key,
    required this.ideas,
    required this.onEdit,
    required this.onDrop,
    required this.onConvert,
    required this.onOpenPrd,
  });

  final List<Idea> ideas;
  final void Function(Idea idea) onEdit;
  final void Function(Idea idea) onDrop;
  final void Function(Idea idea) onConvert;
  final void Function(Idea idea) onOpenPrd;

  @override
  State<IdeasGrid> createState() => _IdeasGridState();
}

class _IdeasGridState extends State<IdeasGrid> {
  final _search = TextEditingController();
  var _show = _Show.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Idea> get _shown {
    if (widget.ideas.length <= _searchFrom) return widget.ideas;
    final words = _search.text.trim().toLowerCase();
    return [
      for (final idea in widget.ideas)
        if ((_show == _Show.all ||
                (_show == _Show.converted) == (idea.prdId != null)) &&
            '${idea.title}\n${idea.content}'.toLowerCase().contains(words))
          idea,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.ideas.length > _searchFrom) ...[
          _filter(context),
          const SizedBox(height: Cobalt.space4),
        ],
        if (shown.isEmpty)
          Text(context.watch<Appearance>().t('idea.noMatch'))
        else
          _posters(shown),
      ],
    );
  }

  Widget _filter(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Wrap(
      spacing: Cobalt.space2,
      runSpacing: Cobalt.space2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: BlockField(
            controller: _search,
            hint: t('idea.search'),
            dense: true,
            onChanged: (_) => setState(() {}),
          ),
        ),
        for (final show in _Show.values)
          BlockChoice(
            label: t('idea.show.${show.name}'),
            selected: show == _show,
            onTap: () => setState(() => _show = show),
          ),
      ],
    );
  }

  Widget _posters(List<Idea> shown) => LayoutBuilder(
    builder: (context, constraints) {
      final w = constraints.maxWidth;
      final cols = w >= Cobalt.bpWide
          ? 3
          : w >= Cobalt.bpNarrow
          ? 2
          : 1;
      const gap = Cobalt.space4;
      return Column(
        children: [
          for (var start = 0; start < shown.length; start += cols)
            Padding(
              padding: EdgeInsets.only(
                bottom: start + cols < shown.length ? gap : 0,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var col = 0; col < cols; col++) ...[
                      if (col > 0) const SizedBox(width: gap),
                      Expanded(
                        child: start + col < shown.length
                            ? IdeaPoster(
                                idea: shown[start + col],
                                onEdit: () => widget.onEdit(shown[start + col]),
                                onDrop: () => widget.onDrop(shown[start + col]),
                                onConvert: () =>
                                    widget.onConvert(shown[start + col]),
                                onOpenPrd: () =>
                                    widget.onOpenPrd(shown[start + col]),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
