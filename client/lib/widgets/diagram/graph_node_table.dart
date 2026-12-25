import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/cobalt.dart';
import 'diagram_scene.dart';
import 'graph_model.dart';

const _padX = 12.0;
const _padY = 6.0;
const _between = 12.0;

/// A class or an entity: its name on a band, then its rows in columns.
class NodeTable {
  NodeTable(GraphNode node, this.b) {
    final palette = b.palette;
    _tag = node.tag == null
        ? null
        : b.text(
            '«${node.tag}»',
            size: SceneBuilder.small,
            color: palette.fgSecondary,
          );
    _name = b.text(node.label, bold: true);
    _sections = [
      for (final rows in node.sections!)
        if (rows.isNotEmpty)
          [
            for (final row in rows)
              [
                for (final (i, cell) in row.indexed)
                  b.text(
                    cell,
                    size: SceneBuilder.small,
                    align: TextAlign.left,
                    maxWidth: 280,
                    // A row of cells reads type, name, note.
                    color: row.length > 1 && i != 1
                        ? palette.fgSecondary
                        : null,
                  ),
              ],
          ],
    ];
    _measure();
  }

  final SceneBuilder b;
  late final TextPainter? _tag;
  late final TextPainter _name;
  late final List<List<List<TextPainter>>> _sections;
  final _columns = <double>[];
  late final double _head;
  late final Size size;

  void _measure() {
    for (final row in _sections.expand((s) => s)) {
      for (final (i, cell) in row.indexed) {
        if (i == _columns.length) _columns.add(0);
        _columns[i] = math.max(_columns[i], cell.width);
      }
    }
    final used = _columns.where((w) => w > 0);
    final rowWidth =
        used.fold(0.0, (sum, w) => sum + w) +
        _between * math.max(0, used.length - 1);
    final names = math.max(_name.width, _tag?.width ?? 0);
    _head = _name.height + (_tag?.height ?? 0) + _padY * 2;
    size = Size(
      math.max(math.max(names, rowWidth) + _padX * 2, 80),
      _sections.fold(
        _head,
        (sum, s) =>
            sum + _padY * 2 + s.fold(0.0, (h, row) => h + _rowHeight(row)),
      ),
    );
  }

  double _rowHeight(List<TextPainter> row) =>
      row.map((c) => c.height).fold(0.0, math.max) + 2;

  void draw(Offset at) {
    final palette = b.palette;
    final box = at & size;
    b.rect(box, fill: b.style.ground);
    b.rect(
      Rect.fromLTWH(at.dx, at.dy, size.width, _head),
      fill: palette.surfaceSunken,
    );
    var y = at.dy + _padY;
    for (final line in [?_tag, _name]) {
      b.put(line, Offset(box.center.dx - line.width / 2, y));
      y += line.height;
    }
    y = at.dy + _head;
    for (final section in _sections) {
      b.line(
        Offset(box.left, y),
        Offset(box.right, y),
        color: palette.strokeStrong,
      );
      y += _padY;
      for (final row in section) {
        var x = at.dx + _padX;
        for (final (i, cell) in row.indexed) {
          b.put(cell, Offset(x, y));
          if (_columns[i] > 0) x += _columns[i] + _between;
        }
        y += _rowHeight(row);
      }
      y += _padY;
    }
    b.rect(box, stroke: palette.strokeStrong, width: Cobalt.borderContainer);
  }
}
