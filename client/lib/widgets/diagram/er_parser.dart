import 'diagram_source.dart';
import 'graph_model.dart';

const _name = r'("[^"]+"|[^\s:{}\[\]"|]+)';
final _relation = RegExp(
  '^$_name\\s*(\\|o|\\|\\||\\}o|\\}\\|)(--|\\.\\.|-\\.|\\.-)(o\\||\\|\\||o\\{|\\|\\{)\\s*$_name\\s*(?::\\s*(.*))?\$',
);
final _entity = RegExp(
  '^$_name\\s*(?:\\[([^\\]]*)\\])?(?::::[\\w-]+)?\\s*(\\{)?\\s*(\\})?\$',
);
final _attribute = RegExp(
  r'^(\S+)\s+(\S+)((?:\s+(?:PK|FK|UK),?)*)\s*(?:"([^"]*)")?$',
);

/// Reads an `erDiagram`: entities as tables, counts as crow's feet.
DiagramGraph parseEntities(DiagramSource source) {
  final graph = DiagramGraph();
  GraphNode? open;
  for (final raw in source.lines) {
    final line = raw.trim();
    if (open != null) {
      if (line == '}') {
        open = null;
      } else {
        final m = _attribute.firstMatch(line) ?? broken(line);
        open.sections![0].add([
          cleanLabel(m[1]!),
          cleanLabel(m[2]!),
          [m[3]!.trim(), ?m[4]].where((s) => s.isNotEmpty).join(' '),
        ]);
        _checkRows(graph);
      }
      continue;
    }
    if (RegExp(r'^(?:classDef|class|style)\s').hasMatch(line)) continue;
    if (line.startsWith('direction ')) {
      graph.direction =
          graphDirection(line.substring(10).trim()) ?? graph.direction;
    } else if (_relation.firstMatch(line) case final m?) {
      graph.link(
        GraphEdge(
          graph.node(cleanLabel(m[1]!)).id,
          graph.node(cleanLabel(m[5]!)).id,
          label: cleanLabel(m[6] ?? ''),
          line: m[3] == '--' ? EdgeLine.solid : EdgeLine.dotted,
          tail: _count(m[2]!),
          head: _count(m[4]!),
        ),
      );
    } else if (_entity.firstMatch(line) case final m?) {
      final node = graph.node(cleanLabel(m[1]!));
      if (m[2] != null) node.label = cleanLabel(m[2]!);
      if (m[3] != null) {
        node.sections ??= [[]];
        if (m[4] == null) open = node;
      }
    } else {
      broken(line);
    }
  }
  if (open != null) broken('entity without }');
  return graph..close();
}

/// Rows cost as much to lay out as nodes do.
void _checkRows(DiagramGraph graph) => checkSize(
  0,
  graph.nodes.values.fold(0, (n, node) => n + (node.sections?[0].length ?? 0)),
);

EdgeHead _count(String mark) {
  final many = mark.contains('{') || mark.contains('}');
  final zero = mark.contains('o');
  if (many) return zero ? EdgeHead.zeroOrMany : EdgeHead.many;
  return zero ? EdgeHead.zeroOrOne : EdgeHead.one;
}
