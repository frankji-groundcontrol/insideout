import 'dart:math' as math;

import 'diagram_source.dart';

class XySeries {
  XySeries(this.name, this.values, {required this.bar});

  final String name;
  final List<double> values;
  final bool bar;
}

class XyChart {
  String title = '';
  String xTitle = '';
  String yTitle = '';
  List<String> categories = [];
  (double, double)? xRange;
  (double, double)? yRange;
  final series = <XySeries>[];

  /// How many places the x-axis has.
  int get length =>
      series.map((s) => s.values.length).fold(categories.length, math.max);

  /// What stands under place [i]: its category, or its value in the range.
  String at(int i) {
    if (i < categories.length) return categories[i];
    if (categories.isNotEmpty) return '';
    final range = xRange;
    if (range == null) return '${i + 1}';
    final (low, high) = range;
    return formatNumber(
      length < 2 ? low : low + (high - low) * i / (length - 1),
    );
  }
}

const _number = r'[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?';
final _range = RegExp('($_number)\\s*-->\\s*($_number)\$');
final _list = RegExp(r'\[(.*)\]$');

/// Reads an `xychart-beta`.
XyChart parseXyChart(DiagramSource source) {
  final chart = XyChart()..title = source.title ?? '';
  for (final raw in source.lines) {
    final line = raw.trim();
    final word = line.split(RegExp(r'[\s"\[]')).first;
    final rest = line.substring(word.length).trim();
    switch (word) {
      case 'title':
        chart.title = cleanLabel(rest);
      case 'x-axis':
        final list = _list.firstMatch(rest);
        if (list != null) chart.categories = _items(list[1]!);
        chart.xRange = _limits(rest);
        chart.xTitle = _axisTitle(rest);
      case 'y-axis':
        chart.yRange = _limits(rest);
        chart.yTitle = _axisTitle(rest);
      case 'bar' || 'line':
        final list = _list.firstMatch(rest) ?? broken(line);
        final values = [
          for (final v in _items(list[1]!)) double.tryParse(v) ?? broken(line),
        ];
        if (values.any((v) => !v.isFinite || v.abs() > 1e15)) broken(line);
        final name = cleanLabel(rest.substring(0, list.start));
        chart.series.add(XySeries(name, values, bar: word == 'bar'));
      default:
        broken(line);
    }
  }
  if (chart.series.every((s) => s.values.isEmpty)) broken('no values');
  checkSize(chart.length, chart.series.fold(0, (n, s) => n + s.values.length));
  return chart;
}

(double, double)? _limits(String text) {
  final m = _range.firstMatch(text);
  if (m == null) return null;
  final (low, high) = (double.parse(m[1]!), double.parse(m[2]!));
  return low < high && high - low < 1e15 ? (low, high) : null;
}

String _axisTitle(String rest) =>
    cleanLabel(rest.replaceFirst(_list, '').replaceFirst(_range, ''));

/// The parts of a list, whose commas may stand inside quotes.
List<String> _items(String text) => [
  for (final m in RegExp(r'\s*("[^"]*"|[^,]+)\s*(?:,|$)').allMatches(text))
    if (m[1]!.trim().isNotEmpty) cleanLabel(m[1]!),
];

/// A number as it is read on an axis: 1,200 and 12K, no needless zeros.
String formatNumber(double value) {
  final size = value.abs();
  final (scaled, unit) = size >= 1e9
      ? (value / 1e9, 'B')
      : size >= 1e6
      ? (value / 1e6, 'M')
      : size >= 1e4
      ? (value / 1e3, 'K')
      : (value, '');
  final places = scaled.abs() >= 100
      ? 1
      : scaled.abs() >= 1
      ? 2
      : 4;
  final text = scaled
      .toStringAsFixed(places)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceAllMapped(RegExp(r'(?<!\.\d*)\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '${text == '-0' ? '0' : text}$unit';
}

/// Clean steps that cover [low] to [high].
List<double> axisTicks(double low, double high, {int about = 5}) {
  final span = high > low ? high - low : 1.0;
  final rough = span / about;
  final power = math.pow(10, (math.log(rough) / math.ln10).floor()).toDouble();
  final step =
      [1, 2, 2.5, 5, 10].firstWhere((s) => s * power >= rough * 0.999) * power;
  final first = (low / step + 1e-9).floor();
  final last = math.max(first + 1, (high / step - 1e-9).ceil());
  return [for (var i = first; i <= last; i++) i * step];
}
