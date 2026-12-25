import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/cobalt.dart';

/// The colours and type a diagram is drawn with.
class DiagramStyle {
  const DiagramStyle({
    required this.palette,
    required this.dark,
    required this.font,
    this.scaler = TextScaler.noScaling,
  });

  final Cobalt palette;
  final bool dark;

  /// Carries the family and its fallbacks; size, weight and colour are set per
  /// label.
  final TextStyle font;
  final TextScaler scaler;

  /// What the drawing sits on, and what a label over a line is backed with.
  Color get ground => palette.surfaceRaised;
  Color get line => palette.fgMuted;

  /// Series colours. The brand has one hue, so neighbours differ in lightness
  /// (worst adjacent pair: delta E 26 for colour-blind readers) and every
  /// series is also named beside its mark.
  List<Color> get series => dark
      ? [
          palette.brand,
          palette.fgPrimary,
          palette.strokeStrong,
          palette.fgBrand,
          palette.strokeSubtle,
        ]
      : [
          palette.brand,
          palette.fgPrimary,
          palette.strokeSubtle,
          Cobalt.hue950,
          palette.fgMuted,
        ];

  @override
  bool operator ==(Object other) =>
      other is DiagramStyle &&
      other.palette == palette &&
      other.dark == dark &&
      other.font == font &&
      other.scaler == scaler;

  @override
  int get hashCode => Object.hash(palette, dark, font, scaler);
}

/// A laid-out diagram: marks in drawing order, its size, and what it says.
class DiagramScene {
  DiagramScene._(SceneBuilder b, Rect bounds)
    : _marks = b._marks,
      _texts = b._texts,
      _origin = bounds.topLeft,
      size = bounds.size,
      nodes = [for (final r in b.nodes) r.shift(-bounds.topLeft)],
      description = b._words.join('; ');

  final List<void Function(Canvas)> _marks;
  final List<TextPainter> _texts;
  final Offset _origin;
  final Size size;

  /// The boxes that must never overlap.
  final List<Rect> nodes;

  /// Every label, link and value, for a screen reader.
  final String description;

  void paint(Canvas canvas) {
    canvas.save();
    canvas.translate(-_origin.dx, -_origin.dy);
    for (final mark in _marks) {
      mark(canvas);
    }
    canvas.restore();
  }

  void dispose() {
    for (final text in _texts) {
      text.dispose();
    }
  }
}

/// Collects the marks of one diagram and the room they take.
class SceneBuilder {
  SceneBuilder(this.style);

  static const body = 14.0;
  static const small = 12.0;

  /// A label wraps here.
  static const wrap = 200.0;

  final DiagramStyle style;
  final List<Rect> nodes = [];
  final _marks = <void Function(Canvas)>[];
  final _texts = <TextPainter>[];
  final _words = <String>[];
  Rect? _bounds;

  Cobalt get palette => style.palette;

  void say(String words) => _words.add(words.replaceAll('\n', ' '));

  /// Makes room for [r].
  void include(Rect r) => _bounds = _bounds?.expandToInclude(r) ?? r;

  /// [value] measured, wrapped at [maxWidth]; place it with [put].
  TextPainter text(
    String value, {
    double size = body,
    bool bold = false,
    Color? color,
    double maxWidth = wrap,
    TextAlign align = TextAlign.center,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: style.font.copyWith(
          fontSize: size,
          height: 1.35,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: color ?? palette.fgPrimary,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      textScaler: style.scaler,
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth);
    _texts.add(painter);
    return painter;
  }

  /// Draws [painter] at [at]; [backed] hides what runs behind it.
  void put(TextPainter painter, Offset at, {bool backed = false}) {
    if (backed) {
      rect((at & painter.size).inflate(2), fill: style.ground);
    }
    include(at & painter.size);
    _marks.add((canvas) => painter.paint(canvas, at));
  }

  void putCentred(TextPainter painter, Offset centre, {bool backed = false}) =>
      put(
        painter,
        centre - Offset(painter.width / 2, painter.height / 2),
        backed: backed,
      );

  void rect(Rect r, {Color? fill, Color? stroke, double width = 1}) =>
      path(Path()..addRect(r), fill: fill, stroke: stroke, width: width);

  void line(
    Offset a,
    Offset b, {
    Color? color,
    double width = 1,
    bool dashed = false,
  }) => path(
    Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy),
    stroke: color ?? style.line,
    width: width,
    dash: dashed ? const [5, 4] : null,
  );

  void path(
    Path path, {
    Color? fill,
    Color? stroke,
    double width = 1,
    List<double>? dash,
  }) {
    include(path.getBounds().inflate(stroke == null ? 0 : width / 2));
    if (fill != null) {
      final paint = Paint()..color = fill;
      _marks.add((canvas) => canvas.drawPath(path, paint));
    }
    if (stroke != null) {
      final paint = Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = width;
      final drawn = dash == null ? path : _dashed(path, dash);
      _marks.add((canvas) => canvas.drawPath(drawn, paint));
    }
  }

  DiagramScene finish() =>
      DiagramScene._(this, (_bounds ?? Rect.zero).inflate(Cobalt.space2));

  /// Frees the labels of a diagram given up half way.
  void discard() => finish().dispose();
}

Path _dashed(Path path, List<double> dash) {
  final out = Path();
  for (final metric in path.computeMetrics()) {
    var at = 0.0;
    for (var i = 0; at < metric.length; i++) {
      final next = math.min(at + dash[i % dash.length], metric.length);
      if (i.isEven) out.addPath(metric.extractPath(at, next), Offset.zero);
      at = next;
    }
  }
  return out;
}
