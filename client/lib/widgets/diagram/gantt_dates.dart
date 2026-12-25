/// The dates of a gantt chart: its `dateFormat`, its durations, and the days
/// it leaves out.
class GanttDates {
  String format = 'YYYY-MM-DD';

  /// `weekends`, day names, and dates, as the source lists them.
  final excludes = <String>{};

  static const _days = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
  ];
  static final _token = RegExp(r'YYYY|YY|MM|DD|HH|mm|ss|SSS|X|x|M|D|H|m|s');
  static final _duration = RegExp(r'^(\d+(?:\.\d+)?)\s*(ms|[smhdwMy])$');

  /// Dates in UTC, so no day is 23 hours long.
  DateTime? date(String text) {
    final parts = <String>[];
    var at = 0;
    final pattern = StringBuffer('^');
    for (final m in _token.allMatches(format)) {
      pattern
        ..write(RegExp.escape(format.substring(at, m.start)))
        ..write(switch (m[0]!) {
          'YYYY' => r'(\d{4})',
          'X' || 'x' => r'(\d{1,14})',
          'SSS' => r'(\d{3})',
          _ => r'(\d{1,2})',
        });
      parts.add(m[0]!);
      at = m.end;
    }
    pattern.write(RegExp.escape(format.substring(at)));
    final match = RegExp('$pattern\$').firstMatch(text.trim());
    // Any chart may fall back to the plain form.
    if (match == null) {
      return RegExp(
            r'^\d{4}-\d\d-\d\d(?:[T ]\d\d:\d\d(?::\d\d)?)?$',
          ).hasMatch(text.trim())
          ? DateTime.tryParse(
              '${text.trim().replaceFirst(' ', 'T')}${text.trim().length > 10 ? 'Z' : 'T00:00Z'}',
            )
          : null;
    }
    int part(String long, int missing, [String? short]) {
      final i = parts.indexWhere((p) => p == long || p == short);
      return i < 0 ? missing : int.parse(match[i + 1]!);
    }

    if (parts.contains('X') || parts.contains('x')) {
      final ms = part('X', 0) * 1000 + part('x', 0);
      return ms.abs() > 1e14
          ? null
          : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    final year = part('YYYY', 2000 + part('YY', 0));
    final month = part('MM', 1, 'M');
    final day = part('DD', 1, 'D');
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime.utc(
      year,
      month,
      day,
      part('HH', 0, 'H'),
      part('mm', 0, 'm'),
      part('ss', 0, 's'),
    );
  }

  /// [start] and as long as [text] says, passing over the days left out; null
  /// when [text] is not a duration.
  DateTime? after(DateTime start, String text) {
    final m = _duration.firstMatch(text.trim());
    if (m == null) return null;
    final count = double.parse(m[1]!);
    if (count > 1e6) return null;
    final whole = count.round();
    switch (m[2]!) {
      case 'M':
        return DateTime.utc(
          start.year,
          start.month + whole,
          start.day,
          start.hour,
          start.minute,
        );
      case 'y':
        return DateTime.utc(
          start.year + whole,
          start.month,
          start.day,
          start.hour,
          start.minute,
        );
    }
    final unit = switch (m[2]!) {
      'ms' => 1,
      's' => 1000,
      'm' => 60000,
      'h' => 3600000,
      'd' => 86400000,
      _ => 604800000,
    };
    var end = start.add(Duration(milliseconds: (count * unit).round()));
    if (excludes.isEmpty || unit < 86400000) return end;
    var day = start;
    // A year of days left out in a row ends the search.
    for (
      var skipped = 0;
      day.isBefore(end) && skipped < 4000;
      day = day.add(const Duration(days: 1))
    ) {
      if (!_left(day)) continue;
      end = end.add(const Duration(days: 1));
      skipped++;
    }
    return end;
  }

  bool _left(DateTime day) =>
      excludes.contains(_days[day.weekday - 1]) ||
      (day.weekday > 5 && excludes.contains('weekends')) ||
      excludes.contains(day.toIso8601String().substring(0, 10));
}
