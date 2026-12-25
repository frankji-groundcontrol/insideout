import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/cobalt.dart';
import 'diagram_scene.dart';
import 'diagram_source.dart';

typedef PieChart = ({
  String title,
  bool showData,
  List<(String, double)> slices,
});

/// Reads a `pie`.
PieChart parsePie(DiagramSource source) {
  var title = source.title ?? '';
  var showData = false;
  final slices = <(String, double)>[];
  for (final raw in [source.rest, ...source.lines]) {
    var line = raw.trim();
    if (line.startsWith('showData')) {
      showData = true;
      line = line.substring('showData'.length).trim();
    }
    if (line.isEmpty) continue;
    if (line.startsWith('title')) {
      title = cleanLabel(line.substring('title'.length));
      continue;
    }
    final m =
        RegExp(r'^("[^"]*"|[^":]+?)\s*:\s*([\d.]+)\s*%?$').firstMatch(line) ??
        broken(line);
    final value = double.tryParse(m[2]!) ?? broken(line);
    slices.add((cleanLabel(m[1]!), value));
  }
  checkSize(slices.length * 5);
  final total = slices.fold(0.0, (sum, s) => sum + s.$2);
  if (total <= 0 || !total.isFinite) broken('nothing to share out');
  return (title: title, showData: showData, slices: slices);
}

const _radius = 96.0;

/// Draws a pie, each slice named beside it with a leader.
void drawPie(PieChart pie, SceneBuilder b) {
  final total = pie.slices.fold(0.0, (sum, s) => sum + s.$2);
  final series = b.style.series;
  final left = <_Label>[];
  final right = <_Label>[];
  if (pie.title.isNotEmpty) b.say(pie.title);
  var from = -math.pi / 2;
  final shown = [
    for (final s in pie.slices)
      if (s.$2 > 0) s,
  ];
  for (final (i, (name, value)) in shown.indexed) {
    final sweep = value / total * math.pi * 2;
    // The last may not wear the colour of the first, which it touches.
    final last = i == shown.length - 1 && i > 0 && i % series.length == 0;
    final color = series[last ? 1 : i % series.length];
    b.path(_slice(from, sweep), fill: color);
    if (shown.length > 1) {
      // A gap of ground on either side of each slice.
      b.line(
        Offset.zero,
        Offset.fromDirection(from, _radius),
        color: b.style.ground,
        width: 2,
      );
    }
    final share = '${_number(value / total * 100)}%';
    final said = pie.showData ? '${_number(value, 2)} ($share)' : share;
    b.say('$name $said');
    final middle = from + sweep / 2;
    (math.cos(middle) >= 0 ? right : left).add(
      _Label(
        middle,
        b.text(
          '$name\n$said',
          size: SceneBuilder.small,
          maxWidth: 150,
          align: TextAlign.left,
        ),
      ),
    );
    from += sweep;
  }
  if (shown.length > 1) {
    b.line(
      Offset.zero,
      const Offset(0, -_radius),
      color: b.style.ground,
      width: 2,
    );
  }
  _labels(left, -1, b);
  _labels(right, 1, b);
  if (pie.title.isNotEmpty) {
    final title = b.text(pie.title, bold: true, maxWidth: 360);
    final top = [
      -_radius,
      for (final l in [...left, ...right]) l.top,
    ].reduce(math.min);
    b.put(title, Offset(-title.width / 2, top - title.height - Cobalt.space4));
  }
}

class _Label {
  _Label(this.angle, this.text);

  final double angle;
  final TextPainter text;
  double top = 0;
}

Path _slice(double from, double sweep) {
  final circle = Rect.fromCircle(center: Offset.zero, radius: _radius);
  // An arc of a whole turn is no arc at all.
  if (sweep > math.pi * 2 - 1e-6) return Path()..addOval(circle);
  return Path()
    ..arcTo(circle, from, sweep, true)
    ..lineTo(0, 0)
    ..close();
}

/// Sets the labels of one side at the height of their slices. Where they would
/// touch, those of the lower half move down and those of the upper half up, so
/// no leader crosses the pie.
void _labels(List<_Label> labels, int side, SceneBuilder b) {
  labels.sort((p, q) => math.sin(p.angle).compareTo(math.sin(q.angle)));
  double place(_Label l) =>
      math.sin(l.angle) * (_radius + 14) - l.text.height / 2;
  final lower = labels.where((l) => math.sin(l.angle) >= 0);
  final upper = labels.where((l) => math.sin(l.angle) < 0).toList();
  var roof = double.infinity;
  for (final l in upper.reversed) {
    l.top = math.min(place(l), roof - l.text.height - 4);
    roof = l.top;
  }
  var floor = upper.isEmpty
      ? double.negativeInfinity
      : upper.last.top + upper.last.text.height + 4;
  for (final l in lower) {
    l.top = math.max(place(l), floor);
    floor = l.top + l.text.height + 4;
  }
  for (final l in labels) {
    final edge = Offset.fromDirection(l.angle, _radius + 3);
    final x = side * (_radius + 28);
    final at = Offset(x, l.top + l.text.height / 2);
    b.path(
      Path()
        ..moveTo(edge.dx, edge.dy)
        ..lineTo(
          math.cos(l.angle) * (_radius + 14),
          math.sin(l.angle) * (_radius + 14),
        )
        ..lineTo(at.dx, at.dy),
      stroke: b.style.line,
    );
    b.put(l.text, Offset(side > 0 ? x + 6 : x - 6 - l.text.width, l.top));
  }
}

String _number(double value, [int places = 1]) =>
    value.toStringAsFixed(places).replaceFirst(RegExp(r'\.?0+$'), '');
