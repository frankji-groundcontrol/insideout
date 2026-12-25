import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'diagram_scene.dart';
import 'diagram_source.dart';

class MindNode {
  MindNode(this.label);

  final String label;
  final children = <MindNode>[];
}

final _shape = RegExp(
  r'^[^\s(\[{)]*(?:\(\((.*)\)\)|\)\)(.*)\(\(|\{\{(.*)\}\}|\[(.*)\]|\((.*)\)|\)(.*)\()$',
  dotAll: true,
);

/// Reads a `mindmap`: deeper lines hang from the nearest shallower one above.
MindNode parseMindmap(DiagramSource source) {
  final open = <(int, MindNode)>[];
  MindNode? root;
  var count = 0;
  for (final line in _wholeLines(source.lines)) {
    final text = line.trim().replaceFirst(
      RegExp(r'\s*(?:::icon\(.*\)|:::[\w -]+)$'),
      '',
    );
    if (text.isEmpty) continue;
    final depth = line.length - line.trimLeft().length;
    final shaped = _shape.firstMatch(text);
    final inner = shaped == null
        ? null
        : [for (var i = 1; i <= 6; i++) shaped[i]].nonNulls.first;
    final node = MindNode(
      cleanLabel(inner ?? text.replaceFirst(RegExp(r'^[-*] '), '')),
    );
    checkSize(++count);
    while (open.isNotEmpty && open.last.$1 >= depth) {
      open.removeLast();
    }
    if (open.isEmpty) {
      // A line as shallow as the root still belongs to it.
      if (root == null) {
        root = node;
      } else {
        root.children.add(node);
        open.add((-1, root));
      }
    } else {
      open.last.$2.children.add(node);
    }
    open.add((depth, node));
  }
  return root ?? broken('no root');
}

/// Lines, with a quoted label that runs over several joined up.
Iterable<String> _wholeLines(List<String> lines) sync* {
  final held = <String>[];
  var quotes = 0;
  for (final line in lines) {
    held.add(line);
    quotes += '"'.allMatches(line).length;
    if (quotes.isOdd) continue;
    yield held.join('\n');
    held.clear();
  }
  if (held.isNotEmpty) broken('open quote');
}

const _columnGap = 40.0;
const _rowGap = 10.0;

/// Draws the tree from its root at the left.
void drawMindmap(MindNode root, SceneBuilder b) => _place(root, 0, 0, 0, b);

/// Draws [node] and what hangs from it below [top]; gives its box and the
/// height the whole branch took.
(Rect, double) _place(
  MindNode node,
  double x,
  double top,
  int depth,
  SceneBuilder b,
) {
  final palette = b.palette;
  final first = depth == 0;
  final text = b.text(
    node.label,
    size: depth < 2 ? SceneBuilder.body : SceneBuilder.small,
    bold: depth < 2,
    color: first ? palette.btnFg : null,
  );
  final size = Size(text.width + 24, text.height + (first ? 20 : 12));
  b.say(
    node.children.isEmpty
        ? node.label
        : '${node.label} → ${node.children.map((c) => c.label).join(', ')}',
  );
  final boxes = <Rect>[];
  var y = top;
  for (final child in node.children) {
    final (box, height) = _place(
      child,
      x + size.width + _columnGap,
      y,
      depth + 1,
      b,
    );
    boxes.add(box);
    y += height + _rowGap;
  }
  final below = y - top - _rowGap;
  // A box taller than its branch pushes the next branch down.
  final height = math.max(size.height, below);
  final middle = boxes.isEmpty
      ? top + size.height / 2
      : ((boxes.first.center.dy + boxes.last.center.dy) / 2).clamp(
          top + size.height / 2,
          top + height - size.height / 2,
        );
  final box = Rect.fromLTWH(
    x,
    middle - size.height / 2,
    size.width,
    size.height,
  );
  for (final to in boxes) {
    final (a, z) = (box.centerRight, to.centerLeft);
    final half = (z.dx - a.dx) / 2;
    b.path(
      Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx + half, a.dy, z.dx - half, z.dy, z.dx, z.dy),
      stroke: palette.strokeStrong,
      width: depth == 0 ? 2.5 : 1.5,
    );
  }
  b.nodes.add(box);
  b.rect(
    box,
    fill: first
        ? palette.brand
        : depth == 1
        ? palette.surfaceSunken
        : b.style.ground,
    stroke: first
        ? null
        : depth == 1
        ? palette.strokeStrong
        : palette.strokeSubtle,
    width: depth == 1 ? 1.5 : 1,
  );
  b.putCentred(text, box.center);
  return (box, height);
}
