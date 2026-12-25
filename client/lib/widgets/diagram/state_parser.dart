import 'diagram_source.dart';
import 'graph_model.dart';

/// Reads a `stateDiagram` or `stateDiagram-v2`.
DiagramGraph parseState(DiagramSource source) {
  final parser = _StateParser();
  source.lines.forEach(parser.read);
  if (parser.open.isNotEmpty) broken('state without }');
  return parser.graph..close();
}

const _name = r'(\[\*\]|"[^"]+"|[^\s:{}"<>]+)';
final _transition = RegExp(
  '^$_name(?::::[\\w-]+)?\\s*-->\\s*$_name(?::::[\\w-]+)?\\s*(?::\\s*(.*))?\$',
);
final _described = RegExp('^$_name\\s*:\\s*(.+)\$');
final _aliased = RegExp(r'^state\s+"([^"]*)"\s+as\s+([^\s{]+)\s*(\{)?$');
final _marked = RegExp(r'^state\s+(\S+)\s*(?:<<|\[\[)(\w+)(?:>>|\]\])$');
final _opened = RegExp(r'^state\s+("[^"]*"|[^\s{]+)\s*(\{)?$');
final _ignored = RegExp(r'^(?:classDef|class|style|click|hide|scale)\s');

class _StateParser {
  final graph = DiagramGraph();
  final open = <String>[];
  final _named = <String>{};
  var _inNote = false;

  String? get group => open.lastOrNull;

  void read(String raw) {
    final line = raw.trim();
    if (_inNote) {
      _inNote = line != 'end note';
      return;
    }
    if (line.startsWith('note ')) {
      // A note with a colon ends on its own line.
      _inNote = !line.contains(':');
      return;
    }
    if (_ignored.hasMatch(line) || line == '--') return;
    if (line == '}') {
      if (open.isEmpty) broken(line);
      open.removeLast();
      return;
    }
    if (line.startsWith('direction ')) {
      _turn(graphDirection(line.substring(10).trim()));
      return;
    }
    if (line.startsWith('state ')) {
      _state(line);
      return;
    }
    _link(line);
  }

  void _turn(GraphDirection? direction) {
    if (direction == null) return;
    if (group case final id?) {
      graph.groups[id]!.direction = direction;
    } else {
      graph.direction = direction;
    }
  }

  void _state(String line) {
    if (_aliased.firstMatch(line) case final m?) {
      _open(m[2]!, cleanLabel(m[1]!), m[3] != null);
    } else if (_marked.firstMatch(line) case final m?) {
      graph.node(m[1]!, group: group)
        ..label = ''
        ..shape = m[2] == 'choice' ? NodeShape.diamond : NodeShape.bar;
    } else if (_opened.firstMatch(line) case final m?) {
      final name = cleanLabel(m[1]!);
      _open(name, name, m[2] != null);
    } else {
      broken(line);
    }
  }

  void _open(String id, String title, bool opens) {
    if (opens) {
      graph.open(id, title, group);
      open.add(id);
    } else {
      _node(id).label = title;
    }
  }

  void _link(String line) {
    if (_transition.firstMatch(line) case final m?) {
      graph.link(
        GraphEdge(
          _end(m[1]!, NodeShape.start),
          _end(m[2]!, NodeShape.end),
          label: cleanLabel(m[3] ?? ''),
          head: EdgeHead.arrow,
        ),
      );
    } else if (_described.firstMatch(line) case final m?) {
      final id = cleanLabel(m[1]!);
      final node = _node(id);
      final text = cleanLabel(m[2]!);
      // A second description adds a line.
      node.label = _named.add(id) ? text : '${node.label}\n$text';
    } else if (RegExp('^$_name(?::::[\\w-]+)?\$').hasMatch(line)) {
      _node(cleanLabel(line.split(':::').first));
    } else {
      broken(line);
    }
  }

  GraphNode _node(String id) => graph.node(id, group: group);

  /// `[*]` is the start or the end of the state it stands in.
  String _end(String name, NodeShape shape) {
    if (name != '[*]') return _node(cleanLabel(name)).id;
    final node = _node('${group ?? ''}[*]${shape.name}')
      ..label = ''
      ..shape = shape;
    return node.id;
  }
}
