import 'dart:ui';

import 'graph_model.dart';
import 'graph_placer.dart';
import 'graph_ranks.dart';

/// Lays [graph] out in ranks. Each group is laid out on its own and then
/// stands in its parent as one box, so nothing else can fall inside it; a
/// link that leaves a group keeps a lane through it to its edge.
GraphLayout graphLayout(
  DiagramGraph graph, {
  required Map<String, Size> nodeSizes,
  required Map<String, Size> titleSizes,
  required Map<GraphEdge, Size> labelSizes,
}) => _Layouter(
  graph,
  nodeSizes,
  titleSizes,
  labelSizes,
).layout(null, const {}, graph.direction);

class _Layouter {
  _Layouter(this.graph, this.nodeSizes, this.titleSizes, this.labelSizes) {
    for (final id in graph.order) {
      _inside.putIfAbsent(_parent(id), () => []).add(id);
    }
    for (final edge in graph.edges) {
      final home = _home(edge);
      if (home != null) _edges.putIfAbsent(home.$1, () => []).add(edge);
    }
  }

  final DiagramGraph graph;
  final Map<String, Size> nodeSizes;
  final Map<String, Size> titleSizes;
  final Map<GraphEdge, Size> labelSizes;
  final _inside = <String?, List<String>>{};
  final _edges = <String?, List<GraphEdge>>{};

  String? _parent(String id) =>
      graph.groups[id]?.parent ?? graph.nodes[id]?.group;

  /// [id], then each group around it.
  List<String> _path(String id) => [
    for (String? at = id; at != null; at = _parent(at)) at,
  ];

  /// The innermost group that holds both ends (null for the whole drawing);
  /// no home for a link between a group and something inside it.
  (String?,)? _home(GraphEdge edge) {
    final from = _path(edge.from);
    final to = _path(edge.to);
    if (edge.from == edge.to) {
      return graph.nodes.containsKey(edge.from) ? (_parent(edge.from),) : null;
    }
    if (from.contains(edge.to) || to.contains(edge.from)) return null;
    return (from.where(to.contains).firstOrNull,);
  }

  /// The direct child of [group] that holds [id].
  String _childOf(String? group, String id) =>
      _path(id).firstWhere((at) => _parent(at) == group);

  /// Lays out what stands in [group]. [ports] are the links that cross its
  /// border.
  GraphLayout layout(
    String? group,
    Map<GraphEdge, RankPort> ports,
    GraphDirection direction,
  ) {
    final own = _edges[group] ?? const <GraphEdge>[];
    final ranks = GraphRanks(
      items: _inside[group] ?? const [],
      links: [
        for (final e in own)
          if (e.from != e.to)
            (
              edge: e,
              from: _childOf(group, e.from),
              to: _childOf(group, e.to),
              label: _lane(labelSizes[e], direction),
            ),
      ],
      ports: {
        for (final MapEntry(key: e, value: port) in ports.entries)
          e: (_childOf(group, _innerEnd(group!, e)), port),
      },
    );
    final children = <String, GraphLayout>{
      for (final id in _inside[group] ?? const <String>[])
        if (graph.groups.containsKey(id))
          id: layout(
            id,
            ranks.portsOf(id),
            // A group that stands alone may run its own way.
            ranks.portsOf(id).isEmpty
                ? graph.groups[id]!.direction ?? direction
                : direction,
          ),
    };
    return GraphPlacer(
      items: _inside[group] ?? const [],
      nodeSizes: nodeSizes,
      title: titleSizes[group],
      labelSizes: labelSizes,
      direction: direction,
      ranks: ranks,
      children: children,
      loops: {
        for (final e in own)
          if (e.from == e.to) e.from: e,
      },
    ).place();
  }

  /// The end of [edge] that is inside [group].
  String _innerEnd(String group, GraphEdge edge) =>
      _path(edge.from).contains(group) ? edge.from : edge.to;

  Size _lane(Size? label, GraphDirection direction) => label == null
      ? Size.zero
      : ranksAlong(direction)
      ? label
      : label.flipped;
}
