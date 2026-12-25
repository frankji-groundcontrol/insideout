import 'diagram_source.dart';

enum GraphDirection { down, up, right, left }

GraphDirection? graphDirection(String word) => switch (word.toUpperCase()) {
  'TD' || 'TB' => GraphDirection.down,
  'BT' => GraphDirection.up,
  'LR' => GraphDirection.right,
  'RL' => GraphDirection.left,
  _ => null,
};

enum NodeShape {
  box,
  stadium,
  subroutine,
  cylinder,
  circle,
  doubleCircle,
  diamond,
  hexagon,
  flag,
  slantRight,
  slantLeft,
  trapezoid,
  trapezoidDown,

  /// The state diagram's start and end marks, and its fork bar.
  start,
  end,
  bar,
}

enum EdgeLine { solid, dotted, thick, hidden }

enum EdgeHead {
  none,
  arrow,
  cross,
  dot,

  /// Class relations.
  triangle,
  diamond,
  hollowDiamond,

  /// Entity counts.
  one,
  zeroOrOne,
  many,
  zeroOrMany,
}

class GraphNode {
  GraphNode(this.id, {String? label, this.shape = NodeShape.box})
    : label = label ?? id;

  final String id;
  String label;
  NodeShape shape;

  /// The group it stands in.
  String? group;

  /// Drawn small over the label (a class's `interface`).
  String? tag;

  /// Table rows below the label, a rule before each section; null for a
  /// plain node. An entity's rows have a cell per column.
  List<List<List<String>>>? sections;
}

class GraphEdge {
  GraphEdge(
    this.from,
    this.to, {
    this.label = '',
    this.line = EdgeLine.solid,
    this.tail = EdgeHead.none,
    this.head = EdgeHead.none,
    this.fromLabel = '',
    this.toLabel = '',
    this.length = 1,
  });

  final String from;
  final String to;
  final String label;
  final EdgeLine line;

  /// The mark at [from], and at [to].
  final EdgeHead tail;
  final EdgeHead head;

  /// Counts beside the ends.
  final String fromLabel;
  final String toLabel;

  /// How many ranks it spans at least.
  final int length;
}

class GraphGroup {
  GraphGroup(this.id, this.title, this.parent);

  final String id;
  String title;
  final String? parent;
  GraphDirection? direction;
}

/// Boxes, the links between them, and the groups around them: what a
/// flowchart, state, class or entity diagram comes down to.
class DiagramGraph {
  GraphDirection direction = GraphDirection.down;
  final nodes = <String, GraphNode>{};
  final edges = <GraphEdge>[];
  final groups = <String, GraphGroup>{};

  /// Nodes and groups as the source first names them.
  final order = <String>{};

  GraphNode node(String id, {String? group}) {
    order.add(id);
    final node = nodes.putIfAbsent(id, () => GraphNode(id));
    if (group != null) node.group ??= group;
    checkSize(nodes.length);
    return node;
  }

  void link(GraphEdge edge) {
    final loop = edge.from == edge.to
        ? edges.indexWhere((e) => e.from == edge.from && e.to == edge.to)
        : -1;
    if (loop < 0) {
      edges.add(edge);
    } else {
      // Links from a node to itself share one loop.
      final labels = {edges[loop].label, edge.label}..remove('');
      edges[loop] = GraphEdge(
        edge.from,
        edge.to,
        label: labels.join('\n'),
        line: edge.line,
        tail: edge.tail,
        head: edge.head,
      );
    }
    checkSize(nodes.length, edges.length);
  }

  /// Opens group [id] in [parent]; a group named twice is one group.
  GraphGroup open(String id, String title, String? parent) {
    order.add(id);
    final group = groups.putIfAbsent(id, () => GraphGroup(id, title, parent));
    checkSize(groups.length);
    return group;
  }

  /// Settles names used for both a node and a group, and turns a group with
  /// nothing in it into a node.
  void close() {
    for (final id in groups.keys) {
      final stray = nodes.remove(id);
      if (stray != null && stray.label != id && groups[id]!.title == id) {
        groups[id]!.title = stray.label;
      }
    }
    // Innermost last, so an emptied parent is seen too.
    for (final group in [...groups.values].reversed) {
      final used =
          nodes.values.any((n) => n.group == group.id) ||
          groups.values.any((g) => g.parent == group.id);
      if (used) continue;
      groups.remove(group.id);
      nodes[group.id] = GraphNode(group.id, label: group.title)
        ..group = group.parent;
    }
    if (nodes.isEmpty) throw const FormatException('Nothing to draw');
  }
}
