import 'diagram_source.dart';
import 'gantt_dates.dart';

class GanttTask {
  GanttTask(this.name, this.start, this.end, this.marks, this.section);

  final String name;
  final DateTime start;
  final DateTime end;

  /// `done`, `active`, `crit`, `milestone`.
  final Set<String> marks;
  final String section;
}

typedef Gantt = ({String title, List<GanttTask> tasks});

final _settings = RegExp(
  r'^(?:axisFormat|tickInterval|todayMarker|includes|weekday|weekend|topAxis|inclusiveEndDates|displayMode|click)\b',
);

/// Reads a `gantt`.
Gantt parseGantt(DiagramSource source) {
  final parser = _GanttParser();
  source.lines.map((l) => l.trim()).forEach(parser.read);
  if (parser.tasks.isEmpty) broken('no tasks');
  return (title: parser.title ?? source.title ?? '', tasks: parser.tasks);
}

class _GanttParser {
  final dates = GanttDates();
  final tasks = <GanttTask>[];
  final _byId = <String, GanttTask>{};
  String? title;
  var _section = '';

  void read(String line) {
    if (_settings.hasMatch(line)) return;
    final space = line.indexOf(' ');
    final rest = space < 0 ? '' : line.substring(space + 1).trim();
    switch (space < 0 ? line : line.substring(0, space)) {
      case 'title':
        title = cleanLabel(rest);
      case 'dateFormat':
        dates.format = rest;
      case 'excludes':
        dates.excludes.addAll(
          rest
              .toLowerCase()
              .split(RegExp(r'[\s,]+'))
              .where((s) => s.isNotEmpty),
        );
      case 'section':
        _section = cleanLabel(rest);
      default:
        _task(line);
    }
  }

  void _task(String line) {
    // The name may hold a colon; the last one opens the dates, unless it
    // belongs to a time.
    final colon = line.lastIndexOf(RegExp(r':(?!\d\d\b)'));
    if (colon < 0) broken(line);
    final parts = [
      for (final part in line.substring(colon + 1).split(',')) part.trim(),
    ]..removeWhere((p) => p.isEmpty);
    final marks = <String>{};
    while (parts.isNotEmpty &&
        const {
          'done',
          'active',
          'crit',
          'milestone',
          'vert',
        }.contains(parts.first)) {
      marks.add(parts.removeAt(0));
    }
    if (parts.isEmpty) broken(line);
    // [id,] [start,] length
    String? id;
    if (parts.length > 2 ||
        (parts.length == 2 && _start(parts.first) == null)) {
      id = parts.removeAt(0);
    }
    final start = parts.length > 1
        ? _start(parts.first) ?? broken(line)
        : tasks.lastOrNull?.end ?? broken(line);
    final end = _end(start, parts.last) ?? broken(line);
    if (end.isBefore(start)) broken(line);
    final task = GanttTask(
      cleanLabel(line.substring(0, colon)),
      start,
      end,
      marks,
      _section,
    );
    tasks.add(task);
    checkSize(tasks.length);
    if (id != null) _byId[id] = task;
  }

  /// `after a b` is when the last of them ends.
  DateTime? _start(String text) {
    if (!text.startsWith('after ')) return dates.date(text);
    final ends = [
      for (final id in text.substring(6).split(RegExp(r'\s+')))
        (_byId[id] ?? broken(text)).end,
    ];
    return ends.reduce((a, b) => a.isAfter(b) ? a : b);
  }

  DateTime? _end(DateTime start, String text) {
    if (text.startsWith('until ')) {
      return _byId[text.substring(6).trim()]?.start;
    }
    return dates.after(start, text) ?? dates.date(text);
  }
}
