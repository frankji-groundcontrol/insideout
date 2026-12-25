import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/cobalt.dart';
import 'diagram_scene.dart';
import 'diagram_source.dart';

class QuadrantChart {
  String title = '';

  /// Low end, high end.
  (String, String) x = ('', '');
  (String, String) y = ('', '');

  /// Top right, top left, bottom left, bottom right.
  final names = ['', '', '', ''];
  final points = <(String, Offset)>[];
}

/// Reads a `quadrantChart`.
QuadrantChart parseQuadrant(DiagramSource source) {
  final chart = QuadrantChart()..title = source.title ?? '';
  (String, String) ends(String text) {
    final parts = text.split(RegExp(r'\s*--+>\s*'));
    return (
      cleanLabel(parts.first),
      parts.length > 1 ? cleanLabel(parts[1]) : '',
    );
  }

  for (final raw in source.lines) {
    final line = raw.trim();
    final point = RegExp(
      r'^(.+?)(?::::[\w-]+)?\s*:\s*\[\s*([\d.]+)\s*,\s*([\d.]+)\s*\]',
    ).firstMatch(line);
    final name = RegExp(r'^quadrant-([1-4])\s+(.+)$').firstMatch(line);
    if (line.startsWith('title ')) {
      chart.title = cleanLabel(line.substring(6));
    } else if (line.startsWith('x-axis ')) {
      chart.x = ends(line.substring(7));
    } else if (line.startsWith('y-axis ')) {
      chart.y = ends(line.substring(7));
    } else if (name != null) {
      chart.names[int.parse(name[1]!) - 1] = cleanLabel(name[2]!);
    } else if (point != null) {
      final x = double.tryParse(point[2]!) ?? broken(line);
      final y = double.tryParse(point[3]!) ?? broken(line);
      if (x > 1 || y > 1) broken(line);
      chart.points.add((cleanLabel(point[1]!), Offset(x, y)));
      checkSize(chart.points.length);
    } else if (!line.startsWith('classDef ')) {
      broken(line);
    }
  }
  return chart;
}

const _side = 400.0;

/// Draws a quadrant chart; every point is named beside it.
void drawQuadrant(QuadrantChart chart, SceneBuilder b) {
  final palette = b.palette;
  const half = _side / 2;
  const corners = [
    Offset(half, 0),
    Offset.zero,
    Offset(0, half),
    Offset(half, half),
  ];
  final taken = <Rect>[];
  if (chart.title.isNotEmpty) b.say(chart.title);
  for (final (i, corner) in corners.indexed) {
    b.rect(
      corner & const Size.square(half),
      fill: i.isEven ? palette.surfaceSunken : b.style.ground,
    );
    if (chart.names[i].isEmpty) continue;
    b.say(chart.names[i]);
    final name = b.text(
      chart.names[i],
      bold: true,
      color: palette.fgSecondary,
      maxWidth: half - 24,
    );
    final at = corner + Offset((half - name.width) / 2, 10);
    b.put(name, at);
    taken.add(at & name.size);
  }
  b.line(
    const Offset(half, 0),
    const Offset(half, _side),
    color: palette.strokeSubtle,
  );
  b.line(
    const Offset(0, half),
    const Offset(_side, half),
    color: palette.strokeSubtle,
  );
  b.rect(
    const Rect.fromLTWH(0, 0, _side, _side),
    stroke: palette.strokeStrong,
    width: Cobalt.borderContainer,
  );
  _axes(chart, b);
  final dots = [
    for (final (_, p) in chart.points) Offset(p.dx * _side, (1 - p.dy) * _side),
  ];
  taken.addAll([for (final d in dots) Rect.fromCircle(center: d, radius: 7)]);
  for (final (i, (name, at)) in chart.points.indexed) {
    b.say('$name (${at.dx}, ${at.dy})');
    final text = b.text(name, size: SceneBuilder.small, maxWidth: 140);
    final spot = _spot(dots[i], text.size, taken);
    taken.add(spot);
    b.put(text, spot.topLeft);
  }
  for (final dot in dots) {
    b.path(
      Path()..addOval(Rect.fromCircle(center: dot, radius: 6)),
      fill: palette.brand,
      stroke: b.style.ground,
      width: 2,
    );
  }
  if (chart.title.isNotEmpty) {
    final title = b.text(chart.title, bold: true, maxWidth: _side);
    b.put(title, Offset((_side - title.width) / 2, -title.height - 12));
  }
}

/// The first free place for a label around [dot], or the one that covers the
/// least.
Rect _spot(Offset dot, Size size, List<Rect> taken) {
  final (w, h) = (size.width, size.height);
  final spots = [
    for (final away in const [10.0, 22.0, 34.0]) ...[
      Offset(away, -h / 2),
      Offset(-away - w, -h / 2),
      Offset(-w / 2, away - 2),
      Offset(-w / 2, 2 - away - h),
      Offset(away, away - 10),
      Offset(away, 10 - away - h),
      Offset(-away - w, away - 10),
      Offset(-away - w, 10 - away - h),
    ],
  ].map((o) => (dot + o) & size);
  double covered(Rect r) {
    const field = Rect.fromLTWH(0, 0, _side, _side);
    final inside = r.intersect(field);
    var sum = w * h - math.max(0, inside.width) * math.max(0, inside.height);
    for (final t in taken) {
      if (t.overlaps(r)) {
        final cut = t.intersect(r);
        sum += cut.width * cut.height;
      }
    }
    return sum;
  }

  return spots.reduce((best, r) => covered(r) < covered(best) - 0.5 ? r : best);
}

void _axes(QuadrantChart chart, SceneBuilder b) {
  TextPainter end(String text, TextAlign align, double width) => b.text(
    text,
    size: SceneBuilder.small,
    color: b.palette.fgSecondary,
    maxWidth: width,
    align: align,
  );
  final (left, right) = chart.x;
  final (bottom, top) = chart.y;
  // One name alone is the axis's name, in the middle.
  if (left.isNotEmpty) {
    final text = end(
      left,
      TextAlign.left,
      right.isEmpty ? _side : _side / 2 - 8,
    );
    b.put(
      text,
      Offset(right.isEmpty ? (_side - text.width) / 2 : 0, _side + 8),
    );
  }
  if (right.isNotEmpty) {
    final text = end('$right →', TextAlign.right, _side / 2 - 8);
    b.put(text, Offset(_side - text.width, _side + 8));
  }
  if (bottom.isNotEmpty) {
    final text = end(bottom, TextAlign.right, 90);
    b.put(
      text,
      Offset(
        -10 - text.width,
        top.isEmpty ? (_side - text.height) / 2 : _side - text.height,
      ),
    );
  }
  if (top.isNotEmpty) {
    final text = end('↑ $top', TextAlign.right, 90);
    b.put(text, Offset(-10 - text.width, 0));
  }
  for (final (low, high) in [chart.x, chart.y]) {
    if (low.isNotEmpty) b.say(high.isEmpty ? low : '$low → $high');
  }
}
