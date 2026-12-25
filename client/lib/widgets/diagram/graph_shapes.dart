import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'graph_model.dart';

const _cap = 7.0;

/// Whether a link may meet any part of the shape's side.
bool isBoxy(NodeShape shape) => switch (shape) {
  NodeShape.box || NodeShape.subroutine || NodeShape.bar => true,
  _ => false,
};

double _cut(Size size) => math.min(size.height / 2, 18);

/// The size of a shape around a label of [text].
Size shapeSize(NodeShape shape, Size text) {
  final box = Size(math.max(text.width + 28, 56), text.height + 20);
  switch (shape) {
    case NodeShape.start:
      return const Size.square(18);
    case NodeShape.end:
      return const Size.square(22);
    case NodeShape.bar:
      return const Size(72, 8);
    case NodeShape.circle || NodeShape.doubleCircle:
      final gap = shape == NodeShape.circle ? 18 : 28;
      return Size.square(text.bottomRight(Offset.zero).distance + gap);
    case NodeShape.diamond:
      if (text.isEmpty) return const Size.square(32);
      // The label fits where both its corners meet the sides.
      return Size(text.width * 1.5 + 24, text.height * 1.9 + 28);
    case NodeShape.stadium:
      return Size(box.width + 12, box.height);
    case NodeShape.subroutine:
      return Size(box.width + 12, box.height);
    case NodeShape.cylinder:
      return Size(box.width, box.height + _cap * 3);
    case NodeShape.hexagon ||
        NodeShape.flag ||
        NodeShape.slantLeft ||
        NodeShape.slantRight ||
        NodeShape.trapezoid ||
        NodeShape.trapezoidDown:
      return Size(box.width + _cut(box) * 1.5, box.height);
    case NodeShape.box:
      return box;
  }
}

/// The outline of [shape] in [r], and lines drawn over it.
(Path, Path?) shapePath(NodeShape shape, Rect r) {
  final c = _cut(r.size);
  Path of(List<Offset> points) => Path()..addPolygon(points, true);
  final (tl, tr, br, bl) = (r.topLeft, r.topRight, r.bottomRight, r.bottomLeft);
  Offset x(double d) => Offset(d, 0);
  return switch (shape) {
    NodeShape.box || NodeShape.bar => (Path()..addRect(r), null),
    NodeShape.stadium => (
      Path()
        ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2))),
      null,
    ),
    NodeShape.subroutine => (
      Path()..addRect(r),
      Path()
        ..moveTo(r.left + 6, r.top)
        ..lineTo(r.left + 6, r.bottom)
        ..moveTo(r.right - 6, r.top)
        ..lineTo(r.right - 6, r.bottom),
    ),
    NodeShape.circle || NodeShape.start => (Path()..addOval(r), null),
    NodeShape.doubleCircle ||
    NodeShape.end => (Path()..addOval(r), Path()..addOval(r.deflate(4))),
    NodeShape.diamond => (
      of([r.topCenter, r.centerRight, r.bottomCenter, r.centerLeft]),
      null,
    ),
    NodeShape.hexagon => (
      of([
        tl + x(c),
        tr - x(c),
        r.centerRight,
        br - x(c),
        bl + x(c),
        r.centerLeft,
      ]),
      null,
    ),
    NodeShape.flag => (of([tl, tr, br, bl, r.centerLeft + x(c)]), null),
    NodeShape.slantRight => (of([tl + x(c), tr, br - x(c), bl]), null),
    NodeShape.slantLeft => (of([tl, tr - x(c), br, bl + x(c)]), null),
    NodeShape.trapezoid => (of([tl + x(c), tr - x(c), br, bl]), null),
    NodeShape.trapezoidDown => (of([tl, tr, br - x(c), bl + x(c)]), null),
    NodeShape.cylinder => _cylinder(r),
  };
}

(Path, Path?) _cylinder(Rect r) {
  final top = Rect.fromLTWH(r.left, r.top, r.width, _cap * 2);
  final bottom = Rect.fromLTWH(r.left, r.bottom - _cap * 2, r.width, _cap * 2);
  return (
    Path()
      ..moveTo(r.left, r.top + _cap)
      ..arcTo(top, math.pi, math.pi, false)
      ..lineTo(r.right, r.bottom - _cap)
      ..arcTo(bottom, 0, math.pi, false)
      ..close(),
    Path()..addArc(top, 0, math.pi),
  );
}

/// How far the outline lies inside its bounds on the side [out], at [t] along
/// that side (-1 to 1 from its middle).
double shapeInset(NodeShape shape, Size size, Offset out, double t) {
  final sideways = out.dx != 0;
  final depth = (sideways ? size.width : size.height) / 2;
  final round = 1 - math.sqrt(math.max(0, 1 - t * t));
  final c = _cut(size);
  // The slanted sides lean by [t]: 0 at one corner, the full cut at the other.
  double lean(double by) => sideways ? c * (1 + by) / 2 : 0;
  return switch (shape) {
    NodeShape.diamond => depth * t.abs(),
    NodeShape.circle ||
    NodeShape.doubleCircle ||
    NodeShape.start ||
    NodeShape.end => depth * round,
    NodeShape.stadium => sideways ? size.height / 2 * round : 0,
    NodeShape.cylinder => sideways ? 0 : _cap * round,
    NodeShape.hexagon => sideways ? c * t.abs() : 0,
    NodeShape.flag => out.dx < 0 ? c * (1 - t.abs()) : 0,
    NodeShape.slantRight => lean(t * out.dx),
    NodeShape.slantLeft => lean(-t * out.dx),
    NodeShape.trapezoid => lean(-t),
    NodeShape.trapezoidDown => lean(t),
    NodeShape.box || NodeShape.subroutine || NodeShape.bar => 0,
  };
}
