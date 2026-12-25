import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;

import '../theme/cobalt.dart';
import 'rich_markdown_inline.dart';
import 'rich_markdown_selection.dart';

/// A table as wide as its text; past the window's edge it scrolls sideways.
class MarkdownTable extends StatefulWidget {
  const MarkdownTable({super.key, required this.node, required this.style});

  final md.Element node;
  final TextStyle style;

  @override
  State<MarkdownTable> createState() => _MarkdownTableState();
}

class _MarkdownTableState extends State<MarkdownTable> {
  md.Element get node => widget.node;
  TextStyle get style => widget.style;

  /// Flutter keeps the widths it measured before a web font arrived, so
  /// Chinese text would wrap in a narrow column: measure anew.
  var _fonts = 0;

  void _fontsChanged() => setState(() => _fonts++);

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    super.dispose();
  }

  static const _maxCellWidth = 280.0;

  /// A few letters can ask for a quarter of a million cells; laying them out
  /// blocks the page, so such a table stays text.
  static const _maxCells = 5000;

  Iterable<md.Element> _elements(md.Element parent) =>
      (parent.children ?? const []).whereType<md.Element>();

  Widget _cell(md.Element cell) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: Cobalt.space3,
      vertical: Cobalt.space2,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxCellWidth),
      child: MarkdownInline(
        nodes: cell.children ?? const [],
        style: cell.tag == 'th'
            ? style.copyWith(fontWeight: FontWeight.w700)
            : style,
        textAlign: switch (cell.attributes['align']) {
          'right' => TextAlign.right,
          'center' => TextAlign.center,
          _ => TextAlign.start,
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final rows = [
      for (final part in _elements(node))
        for (final row in _elements(part)) _elements(row).toList(),
    ];
    if (rows.length * rows.first.length > _maxCells) {
      return Text(
        rows
            .map(
              (row) => row
                  .map((cell) => cell.textContent)
                  .where((text) => text.isNotEmpty)
                  .join(' | '),
            )
            .join('\n'),
        style: style,
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SelectionLines(
        child: Table(
          key: ValueKey(_fonts),
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(
            color: palette.strokeSubtle,
            width: Cobalt.borderDivider,
          ),
          children: [
            for (final row in rows)
              TableRow(
                decoration: row.first.tag == 'th'
                    ? BoxDecoration(color: palette.surfaceSunken)
                    : null,
                children: [for (final cell in row) _cell(cell)],
              ),
          ],
        ),
      ),
    );
  }
}
