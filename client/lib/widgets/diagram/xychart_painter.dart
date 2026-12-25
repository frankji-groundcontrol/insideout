import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/cobalt.dart';
import 'diagram_scene.dart';
import 'xychart_parser.dart';

const _height = 240.0;

/// Draws bars side by side and lines over them, on one scale.
void drawXyChart(XyChart chart, SceneBuilder b) => _XyPainter(chart, b).draw();

class _XyPainter {
  _XyPainter(this.chart, this.b);

  final XyChart chart;
  final SceneBuilder b;
  late final int count = chart.length;
  late final double slot = math.max(
    count <= 6
        ? 72
        : count <= 12
        ? 52
        : 28,
    bars.length * 14.0 + 12,
  );
  late final double width = count * slot;
  late final List<XySeries> bars = [
    for (final s in chart.series)
      if (s.bar) s,
  ];
  late final List<XySeries> lines = [
    for (final s in chart.series)
      if (!s.bar) s,
  ];
  late final List<double> ticks = _ticks();

  List<double> _ticks() {
    final all = [for (final s in chart.series) ...s.values];
    final (low, high) = chart.yRange ?? (0.0, 0.0);
    return axisTicks(all.fold(low, math.min), all.fold(high, math.max));
  }

  double _y(double value) =>
      _height * (1 - (value - ticks.first) / (ticks.last - ticks.first));

  double _x(int i) => (i + 0.5) * slot;

  Color _color(XySeries s) =>
      b.style.series[chart.series.indexOf(s) % b.style.series.length];

  String _name(XySeries s) {
    if (s.name.isNotEmpty) return s.name;
    final same = s.bar ? bars : lines;
    final kind = s.bar ? 'bar' : 'line';
    return same.length == 1 ? kind : '$kind ${same.indexOf(s) + 1}';
  }

  void draw() {
    _grid();
    for (final (i, s) in bars.indexed) {
      _drawBars(s, i);
    }
    // The base line goes over the feet of the bars.
    final base = _y(0.0.clamp(ticks.first, ticks.last));
    b.line(Offset(0, base), Offset(width, base), color: b.palette.fgSecondary);
    for (final (i, s) in lines.indexed) {
      _drawLine(s, i);
    }
    _barValues();
    _lineEnds();
    _xLabels();
    _titles();
    if (chart.title.isNotEmpty) b.say(chart.title);
    for (final s in chart.series) {
      b.say(
        '${_name(s)}: ${[for (final (i, v) in s.values.indexed) '${chart.at(i)} ${formatNumber(v)}'].join(', ')}',
      );
    }
  }

  void _grid() {
    for (final tick in ticks) {
      final y = _y(tick);
      b.line(
        Offset(0, y),
        Offset(width, y),
        color: b.palette.strokeSubtle.withValues(alpha: 0.35),
      );
      final text = b.text(
        formatNumber(tick),
        size: SceneBuilder.small,
        color: b.palette.fgMuted,
      );
      b.put(text, Offset(-8 - text.width, y - text.height / 2));
    }
  }

  double get _barWidth => math.min(24, (slot - 10) / bars.length - 2);

  Rect _bar(int i, int series, double value) {
    final room = _barWidth + 2;
    final left = _x(i) - room * bars.length / 2 + room * series + 1;
    final (y, base) = (_y(value), _y(0.0.clamp(ticks.first, ticks.last)));
    return Rect.fromLTRB(
      left,
      math.min(y, base),
      left + _barWidth,
      math.max(y, base),
    );
  }

  void _drawBars(XySeries s, int series) {
    for (final (i, value) in s.values.indexed) {
      b.rect(_bar(i, series, value), fill: _color(s));
    }
  }

  static const _dashes = [
    null,
    [8.0, 4.0],
    [2.0, 3.0],
    [10.0, 3.0, 2.0, 3.0],
  ];

  void _drawLine(XySeries s, int series) {
    final points = [
      for (final (i, v) in s.values.indexed) Offset(_x(i), _y(v)),
    ];
    b.path(
      Path()..addPolygon(points, false),
      stroke: _color(s),
      width: 2,
      dash: _dashes[series % _dashes.length],
    );
    for (final p in points) {
      _marker(p, series, _color(s));
    }
  }

  /// A mark of its own for each line, on a ring of ground.
  void _marker(Offset at, int series, Color color) {
    final path = switch (series % 3) {
      0 => Path()..addOval(Rect.fromCircle(center: at, radius: 5)),
      1 => Path()..addRect(Rect.fromCircle(center: at, radius: 4.5)),
      _ =>
        Path()..addPolygon([
          at + const Offset(0, -6),
          at + const Offset(6, 0),
          at + const Offset(0, 6),
          at + const Offset(-6, 0),
        ], true),
    };
    b.path(path, fill: color, stroke: b.style.ground, width: 2);
  }

  /// A value on the end of every bar, when all of them have the room; on the
  /// points of a line that stands alone.
  void _barValues() {
    final alone = bars.isEmpty && lines.length == 1;
    final marked = alone ? lines : bars;
    final room = alone
        ? slot - 6
        : bars.length == 1
        ? slot - 4
        : _barWidth + 2;
    final labels = [
      for (final s in marked)
        [
          for (final v in s.values)
            b.text(
              formatNumber(v),
              size: SceneBuilder.small,
              color: b.palette.fgSecondary,
            ),
        ],
    ];
    if (labels.expand((l) => l).any((t) => t.width > room)) return;
    for (final (series, s) in marked.indexed) {
      for (final (i, value) in s.values.indexed) {
        final text = labels[series][i];
        final x = alone ? _x(i) : _bar(i, series, value).center.dx;
        final away = alone ? 8.0 : 3.0;
        var y = _y(value) + (value < 0 ? away : -away - text.height);
        for (final line in alone ? const <XySeries>[] : lines) {
          if (i >= line.values.length) continue;
          // Clear of the line's mark, which would vanish behind the value.
          final mark = _y(line.values[i]);
          if (mark < y - 6 || mark > y + text.height + 6) continue;
          y = value < 0 ? mark + 8 : mark - 8 - text.height;
        }
        b.put(
          text,
          Offset(x - text.width / 2, y),
          backed: lines.isNotEmpty && !alone,
        );
      }
    }
  }

  /// Several lines are named at their ends, moved apart where they meet.
  void _lineEnds() {
    if (lines.length < 2) return;
    final ends = [
      for (final s in lines)
        if (s.values.isNotEmpty)
          (
            at: Offset(_x(s.values.length - 1), _y(s.values.last)),
            text: b.text(
              _name(s),
              size: SceneBuilder.small,
              maxWidth: 140,
              align: TextAlign.left,
            ),
          ),
    ]..sort((p, q) => p.at.dy.compareTo(q.at.dy));
    var floor = double.negativeInfinity;
    for (final (:at, :text) in ends) {
      final top = math.max(floor, at.dy - text.height / 2);
      b.line(
        at + const Offset(8, 0),
        Offset(width + 4, top + text.height / 2),
        color: b.palette.strokeSubtle,
      );
      b.put(text, Offset(width + 8, top));
      floor = top + text.height + 2;
    }
  }

  void _xLabels() {
    final labels = [
      for (var i = 0; i < count; i++)
        b.text(
          chart.at(i),
          size: SceneBuilder.small,
          color: b.palette.fgSecondary,
          maxWidth: math.max(slot - 6, 46),
        ),
    ];
    final widest = labels.map((t) => t.width).fold(0.0, math.max);
    // Every second or third when they would touch.
    final every = math.max(1, ((widest + 6) / slot).ceil());
    var bottom = _height + 8;
    for (var i = 0; i < count; i += every) {
      final at = Offset(_x(i) - labels[i].width / 2, _height + 8);
      b.put(labels[i], at);
      bottom = math.max(bottom, at.dy + labels[i].height);
    }
    if (chart.xTitle.isEmpty) return;
    final title = b.text(
      chart.xTitle,
      size: SceneBuilder.small,
      bold: true,
      color: b.palette.fgSecondary,
      maxWidth: width,
    );
    b.put(title, Offset((width - title.width) / 2, bottom + 6));
  }

  /// Title, key and y-axis name, stacked over the plot.
  void _titles() {
    var y = -14.0;
    if (chart.yTitle.isNotEmpty) {
      final name = b.text(
        chart.yTitle,
        size: SceneBuilder.small,
        bold: true,
        color: b.palette.fgSecondary,
      );
      y -= name.height + 6;
      b.put(name, Offset(-36, y));
    }
    if (chart.series.length > 1) y = _key(y - 10);
    if (chart.title.isNotEmpty) {
      final title = b.text(
        chart.title,
        bold: true,
        align: TextAlign.left,
        maxWidth: math.max(width, 280),
      );
      b.put(title, Offset(-36, y - title.height - 10));
    }
  }

  double _key(double bottom) {
    final names = [
      for (final s in chart.series)
        b.text(_name(s), size: SceneBuilder.small, maxWidth: 160),
    ];
    final height = names.map((n) => n.height).reduce(math.max);
    final rows = <List<int>>[[]];
    var x = 0.0;
    for (final (i, name) in names.indexed) {
      if (x + name.width + 44 > width + 36 && rows.last.isNotEmpty) {
        rows.add([]);
        x = 0;
      }
      rows.last.add(i);
      x += name.width + 44;
    }
    final top = bottom - rows.length * (height + 4);
    for (final (r, row) in rows.indexed) {
      x = -36;
      final middle = top + r * (height + 4) + height / 2;
      for (final i in row) {
        final s = chart.series[i];
        if (s.bar) {
          b.rect(
            Rect.fromCenter(
              center: Offset(x + 10, middle),
              width: 12,
              height: 12,
            ),
            fill: _color(s),
          );
        } else {
          final nth = lines.indexOf(s);
          b.path(
            Path()
              ..moveTo(x, middle)
              ..lineTo(x + 20, middle),
            stroke: _color(s),
            width: 2,
            dash: _dashes[nth % _dashes.length],
          );
          _marker(Offset(x + 10, middle), nth, _color(s));
        }
        b.put(names[i], Offset(x + 26, middle - names[i].height / 2));
        x += names[i].width + 26 + Cobalt.space4;
      }
    }
    return top;
  }
}
