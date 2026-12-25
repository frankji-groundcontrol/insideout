import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/cobalt.dart';
import 'diagram_scene.dart';
import 'gantt_parser.dart';

const _width = 460.0;
const _barHeight = 18.0;
const _day = 86400000;

/// Draws a gantt chart: names at the left, bars on one scale of dates.
void drawGantt(Gantt gantt, SceneBuilder b) {
  final tasks = gantt.tasks;
  int ms(DateTime d) => d.millisecondsSinceEpoch;
  final first = tasks.map((t) => ms(t.start)).reduce(math.min);
  final last = math.max(
    tasks.map((t) => ms(t.end)).reduce(math.max),
    first + 1,
  );
  double x(int at) => (at - first) / (last - first) * _width;
  if (gantt.title.isNotEmpty) b.say(gantt.title);

  final names = [
    for (final t in tasks)
      b.text(
        t.name,
        size: SceneBuilder.small,
        maxWidth: 180,
        align: TextAlign.left,
      ),
  ];
  final left = -names.map((n) => n.width).reduce(math.max) - 14;
  final rows = <double>[];
  final sections = <(double, String)>[];
  var y = 0.0;
  for (final (i, task) in tasks.indexed) {
    if (task.section.isNotEmpty &&
        (i == 0 || tasks[i - 1].section != task.section)) {
      sections.add((y, task.section));
      y += 28;
    }
    final height = math.max(names[i].height, _barHeight) + 10;
    rows.add(y + height / 2);
    y += height;
  }
  _dates(first, last, y, x, b);
  for (final (at, section) in sections) {
    b.say(section);
    b.line(
      Offset(left, at + 2),
      Offset(_width, at + 2),
      color: b.palette.strokeSubtle,
    );
    final text = b.text(
      section,
      size: SceneBuilder.small,
      bold: true,
      color: b.palette.fgBrand,
      maxWidth: 400,
    );
    b.put(text, Offset(left, at + 8), backed: true);
  }
  for (final (i, task) in tasks.indexed) {
    b.put(names[i], Offset(left, rows[i] - names[i].height / 2));
    _bar(task, x(ms(task.start)), x(ms(task.end)), rows[i], b);
    b.say(_words(task));
  }
  if (gantt.title.isNotEmpty) {
    final title = b.text(
      gantt.title,
      bold: true,
      maxWidth: 420,
      align: TextAlign.left,
    );
    b.put(title, Offset(left, -title.height - 34));
  }
}

void _bar(GanttTask task, double from, double to, double y, SceneBuilder b) {
  final palette = b.palette;
  final done = task.marks.contains('done');
  final active = task.marks.contains('active');
  final crit = task.marks.contains('crit');
  final fill = done
      ? palette.strokeSubtle
      : active
      ? palette.brand
      : palette.brandSubtle;
  final edge = crit
      ? palette.fgPrimary
      : done || active
      ? null
      : palette.brand;
  final stroke = crit ? Cobalt.borderContainer : 1.5;
  late final Rect box;
  if (task.marks.contains('milestone')) {
    final middle = Offset((from + to) / 2, y);
    box = Rect.fromCircle(center: middle, radius: 8);
    b.path(
      Path()..addPolygon([
        box.topCenter,
        box.centerRight,
        box.bottomCenter,
        box.centerLeft,
      ], true),
      fill: palette.fgPrimary,
    );
  } else {
    box = Rect.fromLTRB(
      from,
      y - _barHeight / 2,
      math.max(to, from + 4),
      y + _barHeight / 2,
    );
    b.rect(box, fill: fill, stroke: edge, width: stroke);
  }
  b.nodes.add(box);
  // What the colour says, in the source's own word.
  final marks = task.marks.where((m) => m != 'milestone').join(', ');
  if (marks.isEmpty) return;
  final text = b.text(
    marks,
    size: SceneBuilder.small,
    color: palette.fgSecondary,
  );
  final after = box.right + 6 + text.width <= _width;
  final before = box.left - 6 - text.width >= 0;
  final at = after || !before ? box.right + 6 : box.left - 6 - text.width;
  b.put(text, Offset(at, y - text.height / 2), backed: true);
}

String _words(GanttTask task) {
  final timed = [task.start, task.end].any((d) => d.hour + d.minute > 0);
  String at(DateTime d) =>
      d.toIso8601String().substring(0, timed ? 16 : 10).replaceFirst('T', ' ');
  final marks = task.marks.isEmpty ? '' : ' (${task.marks.join(', ')})';
  return '${task.name}$marks: ${at(task.start)} → ${at(task.end)}';
}

/// Date lines behind the rows, named above them.
void _dates(
  int first,
  int last,
  double height,
  double Function(int) x,
  SceneBuilder b,
) {
  final span = last - first;
  var right = double.negativeInfinity;
  for (final date in _ticks(first, last)) {
    final at = x(date.millisecondsSinceEpoch);
    b.line(
      Offset(at, 0),
      Offset(at, height),
      color: b.palette.strokeSubtle.withValues(alpha: 0.35),
    );
    final iso = date.toIso8601String();
    final text = b.text(
      span > 700 * _day
          ? iso.substring(0, 7)
          : span > 3 * _day
          ? iso.substring(5, 10)
          : date.hour + date.minute == 0 && span > _day
          ? iso.substring(5, 10)
          : iso.substring(11, 16),
      size: SceneBuilder.small,
      color: b.palette.fgMuted,
    );
    if (at - text.width / 2 < right) continue;
    b.put(text, Offset(at - text.width / 2, -text.height - 6));
    right = at + text.width / 2 + 8;
  }
}

/// At most eight round dates between [first] and [last].
List<DateTime> _ticks(int first, int last) {
  final span = last - first;
  final start = DateTime.fromMillisecondsSinceEpoch(first, isUtc: true);
  const minute = 60000;
  for (final step in const [
    minute, 5 * minute, 15 * minute, 30 * minute, 60 * minute, 180 * minute, //
    360 * minute, 720 * minute, _day, 2 * _day, 7 * _day, 14 * _day,
  ]) {
    if (span / step > 7) continue;
    // Weeks count from the first day of the chart, the rest from midnight.
    final from = step > _day ? first : (first / step).ceil() * step;
    return [
      for (var at = from; at <= last; at += step)
        DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
    ];
  }
  final months = math.max(1, (span / (30 * _day) / 7).ceil());
  return [
    for (var i = start.day == 1 ? 0 : 1; i < 9; i++)
      DateTime.utc(start.year, start.month + i * months),
  ].where((d) => d.millisecondsSinceEpoch <= last).toList();
}
