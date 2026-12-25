import 'dart:math' as math;
import 'dart:ui';

import 'graph_placer.dart';
import 'graph_model.dart';
import 'graph_shapes.dart';

/// Where a link meets a box, and which way is out of it.
typedef LinkEnd = ({Offset at, Offset out});

typedef LinkPath = ({Path path, LinkEnd from, LinkEnd to});

/// The curve of every link of [layout], from border to border. Links that
/// share a side of a box spread along it in the order of where they go.
Map<GraphEdge, LinkPath> linkPaths(DiagramGraph graph, GraphLayout layout) {
  final routes = {
    for (final e in layout.routes.keys) e: [...layout.routes[e]!],
  };
  final ends = <GraphEdge, List<LinkEnd?>>{
    for (final e in routes.keys) e: [null, null],
  };
  final sides = <(String, Offset), List<_End>>{};
  routes.forEach((edge, points) {
    for (final far in [false, true]) {
      final end = _End(edge, points, far);
      sides.putIfAbsent((end.id, end.out), () => []).add(end);
    }
  });
  // Shared sides first; an end alone on its side then lines up with the other
  // end of its link.
  final order = [
    ...sides.entries.where((s) => s.value.length > 1),
    ...sides.entries.where((s) => s.value.length == 1),
  ];
  for (final MapEntry(key: (id, _), value: all) in order) {
    final box = layout.nodes[id] ?? layout.groups[id]!;
    _spread(all, box, graph.nodes[id]?.shape ?? NodeShape.box);
    for (final end in all) {
      ends[end.edge]![end.far ? 1 : 0] = (
        at: end.points[end.first],
        out: end.out,
      );
    }
  }
  return {
    for (final MapEntry(key: e, value: points) in routes.entries)
      if (ends[e] case [final from?, final to?])
        e: (path: _curve(points, from.out.dx != 0), from: from, to: to),
  };
}

/// One end of a link: the middle of its box, then where it leaves the rank.
class _End {
  _End(this.edge, this.points, this.far);

  final GraphEdge edge;
  final List<Offset> points;
  final bool far;

  String get id => far ? edge.to : edge.from;
  int get first => far ? points.length - 1 : 0;
  int get second => far ? points.length - 2 : 1;
  int get third => far ? points.length - 3 : 2;

  late final Offset out = () {
    final way = points[second] - points[first];
    return way.dx.abs() > way.dy.abs()
        ? Offset(way.dx.sign, 0)
        : Offset(0, way.dy.sign);
  }();

  bool get along => out.dx != 0;

  /// Where it goes, measured along the side of the box.
  double get target => along ? points[third].dy : points[third].dx;

  void moveTo(double place, double depth) {
    final mid = points[first];
    points[first] = along
        ? Offset(mid.dx + out.dx * depth, place)
        : Offset(place, mid.dy + out.dy * depth);
    points[second] = along
        ? Offset(points[second].dx, place)
        : Offset(place, points[second].dy);
  }
}

void _spread(List<_End> ends, Rect box, NodeShape shape) {
  final along = ends.first.along;
  final middle = along ? box.center.dy : box.center.dx;
  final length = along ? box.height : box.width;
  final order = [...ends.indexed]
    ..sort((a, b) {
      final by = a.$2.target.compareTo(b.$2.target);
      return by != 0 ? by : a.$1.compareTo(b.$1);
    });
  final n = ends.length;
  final step = n == 1 ? 0.0 : math.min(36, length * 0.6 / (n - 1));
  for (final (i, (_, end)) in order.indexed) {
    var place = middle + (i - (n - 1) / 2) * step;
    if (n == 1 && isBoxy(shape)) {
      place = end.target.clamp(middle - length * 0.3, middle + length * 0.3);
    }
    final depth = (along ? box.width : box.height) / 2;
    end.moveTo(
      place,
      depth -
          shapeInset(shape, box.size, end.out, (place - middle) / (length / 2)),
    );
  }
}

/// Straight across the ranks and for a little beside them, where the heads
/// are, and an S between.
Path _curve(List<Offset> points, bool along) {
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length; i++) {
    final (a, b) = (points[i - 1], points[i]);
    final gap = along ? Offset(b.dx - a.dx, 0) : Offset(0, b.dy - a.dy);
    final stub = gap * math.min(0.3, 16 / math.max(1, gap.distance));
    final (c, d) = (a + gap / 2, b - gap / 2);
    path
      ..lineTo(a.dx + stub.dx, a.dy + stub.dy)
      ..cubicTo(c.dx, c.dy, d.dx, d.dy, b.dx - stub.dx, b.dy - stub.dy)
      ..lineTo(b.dx, b.dy);
  }
  return path;
}
