import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/cobalt.dart';
import 'diagram_scene.dart';
import 'diagram_source.dart';

/// One period and what happened in it; [section] when one starts here.
typedef TimelinePeriod = ({String? section, String name, List<String> events});

typedef Timeline = ({String title, List<TimelinePeriod> periods});

/// Reads a `timeline`.
Timeline parseTimeline(DiagramSource source) {
  var title = source.title ?? '';
  String? section;
  final periods = <TimelinePeriod>[];
  var events = 0;
  for (final raw in source.lines) {
    final line = raw.trim();
    if (line.startsWith('title ')) {
      title = cleanLabel(line.substring(6));
    } else if (line.startsWith('section ')) {
      section = cleanLabel(line.substring(8));
    } else {
      // A colon inside a time (09:30) does not split.
      final parts = line.split(RegExp(r'\s*:(?=\s)\s*|\s+:\s*'));
      final said = [
        for (final part in parts.skip(1))
          if (part.trim().isNotEmpty) cleanLabel(part),
      ];
      events += said.length;
      if (parts.first.trim().isEmpty) {
        if (periods.isEmpty) broken(line);
        periods.last.events.addAll(said);
      } else {
        periods.add((
          section: section,
          name: cleanLabel(parts.first),
          events: said,
        ));
        section = null;
      }
      checkSize(periods.length, events);
    }
  }
  if (periods.isEmpty) broken('no periods');
  return (title: title, periods: periods);
}

/// Draws a timeline from the top down, so it stays readable in a narrow
/// column: periods left of the line, events right of it.
void drawTimeline(Timeline timeline, SceneBuilder b) {
  final palette = b.palette;
  final names = [
    for (final p in timeline.periods)
      b.text(p.name, bold: true, maxWidth: 140, align: TextAlign.right),
  ];
  final events = [
    for (final p in timeline.periods)
      [
        for (final e in p.events)
          b.text(e, maxWidth: 320, align: TextAlign.left),
      ],
  ];
  var y = 0.0;
  if (timeline.title.isNotEmpty) {
    b.say(timeline.title);
    final title = b.text(
      timeline.title,
      bold: true,
      maxWidth: 420,
      align: TextAlign.left,
    );
    b.put(title, Offset(-names.map((n) => n.width).reduce(math.max) - 24, 0));
    y = title.height + Cobalt.space4;
  }
  final top = y;
  final marks = <double>[];
  for (final (i, period) in timeline.periods.indexed) {
    if (period.section case final section?) {
      final text = b.text(
        section,
        size: SceneBuilder.small,
        bold: true,
        maxWidth: 320,
        color: palette.fgBrand,
      );
      b.put(text, Offset(24, y));
      b.say(section);
      y += text.height + Cobalt.space2;
    }
    b.say('${period.name}: ${period.events.join(', ')}');
    final mark = y + 6 + b.text('0').height / 2;
    marks.add(mark);
    b.put(names[i], Offset(-24 - names[i].width, y + 6));
    var bottom = y + 6 + names[i].height;
    for (final event in events[i]) {
      final box = Rect.fromLTWH(24, y, event.width + 20, event.height + 12);
      b.nodes.add(box);
      b.rect(box, fill: palette.surfaceSunken, stroke: palette.strokeSubtle);
      b.put(event, box.topLeft + const Offset(10, 6));
      y = box.bottom + 6;
      bottom = math.max(bottom, box.bottom);
    }
    y = bottom + Cobalt.space4;
  }
  b.line(
    Offset(0, top),
    Offset(0, y - Cobalt.space4),
    color: palette.strokeStrong,
    width: 2,
  );
  for (final mark in marks) {
    b.rect(
      Rect.fromCircle(center: Offset(0, mark), radius: 6),
      fill: palette.brand,
      stroke: b.style.ground,
      width: 2,
    );
  }
}
