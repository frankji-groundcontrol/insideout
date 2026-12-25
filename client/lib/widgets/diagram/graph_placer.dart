import 'dart:math' as math;
import 'dart:ui';

import '../../features/project/roadmap_flow_layout.dart';
import 'graph_model.dart';
import 'graph_ranks.dart';

/// Where everything of a graph goes. A route is the points a link runs
/// through, from its first end to its second, with a level stretch across
/// every rank it passes.
typedef GraphLayout = ({
  Size size,
  Map<String, Rect> nodes,
  Map<String, Rect> groups,
  Map<GraphEdge, List<Offset>> routes,
  Map<GraphEdge, Offset> labels,
});

const _padding = 14.0;
const _loopRoom = 34.0;

/// Ranks that run left to right, or right to left.
bool ranksAlong(GraphDirection d) =>
    d == GraphDirection.right || d == GraphDirection.left;

/// Turns the ranks of one group into places.
class GraphPlacer {
  GraphPlacer({
    required this.items,
    required this.nodeSizes,
    required this.title,
    required this.labelSizes,
    required this.direction,
    required this.ranks,
    required this.children,
    required this.loops,
  });

  final List<String> items;
  final Map<String, Size> nodeSizes;

  /// The group's title; null for the whole drawing, which has no border.
  final Size? title;
  final Map<GraphEdge, Size> labelSizes;
  final GraphDirection direction;
  final GraphRanks ranks;
  final Map<String, GraphLayout> children;

  /// The link each item has to itself.
  final Map<String, GraphEdge> loops;

  late final along = ranksAlong(direction);
  late final flow = roadmapFlowLayout(
    columns: ranks.columns,
    links: ranks.legs,
    sizes: {
      for (final id in items) id: along ? _size(id) : _size(id).flipped,
      ...ranks.lanes,
    },
    columnGap: ranks.doubled ? 38 : 56,
    rowGap: 28,
  );
  late final columnX = _columns();
  final nodes = <String, Rect>{};
  final groups = <String, Rect>{};
  final routes = <GraphEdge, List<Offset>>{};
  final labels = <GraphEdge, Offset>{};

  /// The room [id] takes, with that of a link to itself on its right.
  Size _size(String id) {
    final size = children[id]?.size ?? nodeSizes[id]!;
    final loop = loops[id];
    if (loop == null) return size;
    final label = labelSizes[loop];
    return Size(
      size.width + _loopRoom + (label == null ? 0 : label.width),
      math.max(size.height, label?.height ?? 0),
    );
  }

  /// Start and end of each rank.
  List<(double, double)> _columns() {
    final out = <(double, double)>[];
    for (final ids in flow.order) {
      final x = flow.topLeft[ids.first]!.dx;
      out.add((x, x + ids.map(_depth).fold(0.0, math.max)));
    }
    return out;
  }

  double _depth(String id) =>
      ranks.lanes[id]?.width ?? (along ? _size(id).width : _size(id).height);

  /// From rank space, where ranks run left to right, to the drawing.
  Offset _real(Offset p) => switch (direction) {
    GraphDirection.right => p,
    GraphDirection.left => Offset(flow.size.width - p.dx, p.dy),
    GraphDirection.down => Offset(p.dy, p.dx),
    GraphDirection.up => Offset(p.dy, flow.size.width - p.dx),
  };

  Rect _box(String id) {
    final size = ranks.lanes[id] ?? _size(id);
    final room = ranks.lanes.containsKey(id) || along ? size : size.flipped;
    final (start, end) = columnX[ranks.rankOf[id]!];
    final at = Offset(
      start + (end - start - room.width) / 2,
      flow.topLeft[id]!.dy,
    );
    return Rect.fromPoints(
      _real(at),
      _real(at + room.bottomRight(Offset.zero)),
    );
  }

  GraphLayout place() {
    // The title takes a line of its own at the top.
    final title = this.title;
    final inset = title == null
        ? Offset.zero
        : Offset(_padding, _padding + title.height + 6);
    final content = along ? flow.size : flow.size.flipped;
    final width = math.max(content.width, title?.width ?? 0);
    final origin = inset + Offset((width - content.width) / 2, 0);
    final size = title == null
        ? content
        : Size(width + _padding * 2, content.height + inset.dy + _padding);
    for (final id in items) {
      final box = _box(id).shift(origin);
      final child = children[id];
      if (child == null) {
        final real = nodeSizes[id]!;
        nodes[id] = Rect.fromLTWH(
          box.left,
          box.center.dy - real.height / 2,
          real.width,
          real.height,
        );
      } else {
        groups[id] = box;
        nodes.addAll(
          child.nodes.map((k, r) => MapEntry(k, r.shift(box.topLeft))),
        );
        groups.addAll(
          child.groups.map((k, r) => MapEntry(k, r.shift(box.topLeft))),
        );
        labels.addAll(child.labels.map((k, p) => MapEntry(k, p + box.topLeft)));
        for (final MapEntry(:key, :value) in child.routes.entries) {
          if (!ranks.runs.containsKey(key)) {
            routes[key] = [for (final p in value) p + box.topLeft];
          }
        }
      }
    }
    ranks.runs.forEach((edge, run) => _route(edge, run, origin, size));
    return (
      size: size,
      nodes: nodes,
      groups: groups,
      routes: routes,
      labels: labels,
    );
  }

  /// Joins the lanes of [edge] here to its way through the child groups.
  void _route(GraphEdge edge, RankRun run, Offset origin, Size size) {
    final from = run.from == null
        ? null
        : _leave(run.from!, edge, run, origin, leaving: true);
    final to = run.to == null
        ? null
        : _leave(run.to!, edge, run, origin, leaving: false);
    final points =
        from ??
        [_border(run.lanes.firstOrNull, to?.first, origin, size, end: false)];
    final end =
        to ??
        [_border(run.lanes.lastOrNull, from?.last, origin, size, end: true)];
    for (final (i, id) in run.lanes.indexed) {
      final (start, stop) = columnX[ranks.rankOf[id]!];
      final y = _laneY(id);
      final next = i + 1 < run.lanes.length
          ? _laneY(run.lanes[i + 1])
          : _across(end.first, origin);
      if (_needless(id, _across(points.last, origin), next)) continue;
      points.add(_real(Offset(start, y)) + origin);
      if (stop > start) points.add(_real(Offset(stop, y)) + origin);
      if (id == run.label) {
        labels[edge] = _real(Offset((start + stop) / 2, y)) + origin;
      }
    }
    points.addAll(end);
    routes[edge] = run.flipped ? points.reversed.toList() : points;
  }

  double _laneY(String lane) =>
      flow.topLeft[lane]!.dy + ranks.lanes[lane]!.height / 2;

  double _across(Offset at, Offset origin) =>
      along ? at.dy - origin.dy : at.dx - origin.dx;

  /// Whether a link may cut straight from [before] to [after] over the rank of
  /// [lane], which holds only labels and none of them in the way.
  bool _needless(String lane, double before, double after) {
    if (!ranks.doubled || ranks.lanes[lane] != Size.zero) return false;
    final rank = ranks.columns[ranks.rankOf[lane]!];
    final reach = (after - before).abs() * 0.4 + 8;
    return rank.every((other) {
      final size = ranks.lanes[other];
      if (size == null) return false;
      return size.height == 0 ||
          (_laneY(other) - (before + after) / 2).abs() >
              size.height / 2 + reach;
    });
  }

  /// The way of [edge] from inside [id] to the edge of its rank, or the other
  /// way round.
  List<Offset> _leave(
    String id,
    GraphEdge edge,
    RankRun run,
    Offset origin, {
    required bool leaving,
  }) {
    final box = _box(id).shift(origin);
    final inner = children[id]?.routes[edge];
    // Routes inside were turned to run the way of [edge].
    final way = [
      if (inner == null)
        (nodes[id] ?? box).center
      else
        for (final p in run.flipped ? inner.reversed : inner) p + box.topLeft,
    ];
    // Straight on to the border when nothing else is on the way.
    if (run.lanes.isEmpty && (run.from == null || run.to == null)) return way;
    final (start, end) = columnX[ranks.rankOf[id]!];
    final last = leaving ? way.last : way.first;
    final side = _level(_real(Offset(leaving ? end : start, 0)) + origin, last);
    if ((side - last).distance < 0.5) return way;
    return leaving ? [...way, side] : [side, ...way];
  }

  /// [at] moved level with [other] across the ranks.
  Offset _level(Offset at, Offset other) =>
      along ? Offset(at.dx, other.dy) : Offset(other.dx, at.dy);

  /// Where a link meets the group's edge: level with its outermost [lane], or
  /// with [beside] when it has none.
  Offset _border(
    String? lane,
    Offset? beside,
    Offset origin,
    Size size, {
    required bool end,
  }) {
    final at = lane == null
        ? beside!
        : _real(
                Offset(
                  0,
                  flow.topLeft[lane]!.dy + ranks.lanes[lane]!.height / 2,
                ),
              ) +
              origin;
    final far =
        (direction == GraphDirection.right ||
            direction == GraphDirection.down) ==
        end;
    return _level(far ? size.bottomRight(Offset.zero) : Offset.zero, at);
  }
}
