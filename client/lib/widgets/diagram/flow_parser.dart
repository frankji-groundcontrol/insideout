import 'diagram_source.dart';
import 'graph_model.dart';

/// Reads a `flowchart` or `graph`.
DiagramGraph parseFlow(DiagramSource source) => _FlowParser().parse(source);

/// Opening bracket, closing bracket, shape; longest opening first.
const _shapes = [
  ('(((', ')))', NodeShape.doubleCircle),
  ('((', '))', NodeShape.circle),
  ('([', '])', NodeShape.stadium),
  ('[[', ']]', NodeShape.subroutine),
  ('[(', ')]', NodeShape.cylinder),
  ('{{', '}}', NodeShape.hexagon),
  ('[/', '/]', NodeShape.slantRight),
  ('[/', r'\]', NodeShape.trapezoid),
  (r'[\', r'\]', NodeShape.slantLeft),
  (r'[\', '/]', NodeShape.trapezoidDown),
  ('(', ')', NodeShape.box),
  ('[', ']', NodeShape.box),
  ('{', '}', NodeShape.diamond),
  ('>', ']', NodeShape.flag),
];

/// The names the `A@{ shape: ... }` form uses.
const _namedShapes = {
  'stadium': NodeShape.stadium,
  'pill': NodeShape.stadium,
  'terminal': NodeShape.stadium,
  'subproc': NodeShape.subroutine,
  'fr-rect': NodeShape.subroutine,
  'cyl': NodeShape.cylinder,
  'cylinder': NodeShape.cylinder,
  'database': NodeShape.cylinder,
  'db': NodeShape.cylinder,
  'circle': NodeShape.circle,
  'circ': NodeShape.circle,
  'dbl-circ': NodeShape.doubleCircle,
  'diam': NodeShape.diamond,
  'diamond': NodeShape.diamond,
  'decision': NodeShape.diamond,
  'hex': NodeShape.hexagon,
  'hexagon': NodeShape.hexagon,
  'lean-r': NodeShape.slantRight,
  'lean-l': NodeShape.slantLeft,
  'trap-b': NodeShape.trapezoid,
  'trap-t': NodeShape.trapezoidDown,
  'odd': NodeShape.flag,
};

/// Any script may name a node, so everything past ASCII counts.
final _id = RegExp(
  r'''(?:[\w$#*+/\\'!?,]|[^\x00-\x7F]|\.(?!-)|-(?=[^\x00-\x7F]|\w))+''',
);
final _ignored = RegExp(r'^(?:classDef|class|style|linkStyle|click)\s');
final _class = RegExp(r':::[\w-]+');
final _attributes = RegExp(r'@\{([^}]*)\}');
final _edgeId = RegExp(r'[\w-]+@(?=[<xo]?[-=.~])');
final _fullLink = RegExp(
  r'(?:([<xo])(?=[-=]))?(?:(-{2,})(>|[xo](?=[\s|])|-)|(={2,})(>|[xo](?=[\s|])|=)|(-\.+-)(>|[xo](?=[\s|]))?|(~{3,}))',
);
final _textLink = RegExp(
  r'(?:([<xo])(?=[-=]))?(?:--(?!-)\s*("[^"]*"|[^\n]+?)\s*(-{2,})(>|[xo](?=[\s|])|-)'
  r'|==(?!=)\s*("[^"]*"|[^\n]+?)\s*(={2,})(>|[xo](?=[\s|])|=)'
  r'|-\.(?![-.])\s*("[^"]*"|[^\n]+?)\s*(\.+-)(>|[xo](?=[\s|]))?)',
);
final _pipeLabel = RegExp(r'\s*\|\s*("[^"]*"|[^|]*)\|');

class _FlowParser {
  final graph = DiagramGraph();
  final open = <String>[];
  var text = '';
  var at = 0;

  String? get group => open.lastOrNull;

  DiagramGraph parse(DiagramSource source) {
    final head = RegExp(r'^(\w*)\s*;?').firstMatch(source.rest)!;
    graph.direction = graphDirection(head[1]!) ?? GraphDirection.down;
    final tail = graphDirection(head[1]!) == null
        ? source.rest
        : source.rest.substring(head.end);
    for (final line in _statements([tail, ...source.lines])) {
      _statement(line);
    }
    if (open.isNotEmpty) broken('subgraph without end');
    graph.close();
    return graph;
  }

  /// Splits at new lines and semicolons that are not inside quotes.
  Iterable<String> _statements(List<String> lines) sync* {
    final all = lines.join('\n');
    var start = 0;
    var quoted = false;
    for (var i = 0; i <= all.length; i++) {
      final c = i < all.length ? all[i] : '\n';
      if (c == '"') quoted = !quoted;
      // `#quot;` ends in a semicolon of its own.
      final entity =
          c == ';' &&
          RegExp(r'[#&]\w+$').hasMatch(all.substring(i < 10 ? 0 : i - 10, i));
      if (i == all.length ||
          (!quoted && (c == '\n' || (c == ';' && !entity)))) {
        final statement = all.substring(start, i).trim();
        if (statement.isNotEmpty) yield statement;
        start = i + 1;
      }
    }
    if (quoted) broken('open quote');
  }

  void _statement(String line) {
    if (_ignored.hasMatch(line)) return;
    if (line == 'end') {
      if (open.isEmpty) broken(line);
      open.removeLast();
      return;
    }
    final direction = RegExp(r'^direction\s+(\w+)$').firstMatch(line);
    if (direction != null) {
      if (group case final id?) {
        graph.groups[id]!.direction = graphDirection(direction[1]!);
      }
      return;
    }
    if (RegExp(r'^subgraph\b').hasMatch(line)) {
      _subgraph(line.substring('subgraph'.length).trim());
      return;
    }
    text = line;
    at = 0;
    _chain();
  }

  void _subgraph(String rest) {
    final named = RegExp(r'^([^\s\[]+)\s*\[(.*)\]$').firstMatch(rest);
    final title = cleanLabel(named?[2] ?? rest);
    var id = named?[1] ?? cleanLabel(rest);
    if (id.isEmpty) id = 'subgraph ${graph.groups.length + 1}';
    graph.open(id, title, group);
    open.add(id);
  }

  /// `A --> B & C -->|text| D`.
  void _chain() {
    var from = _nodes();
    while (true) {
      _space();
      if (at >= text.length) return;
      final link = _link();
      final to = _nodes();
      for (final a in from) {
        for (final b in to) {
          graph.link(link(a, b));
        }
      }
      from = to;
    }
  }

  void _space() {
    while (at < text.length && text[at].trim().isEmpty) {
      at++;
    }
  }

  RegExpMatch? _take(RegExp pattern) {
    final match = pattern.matchAsPrefix(text, at) as RegExpMatch?;
    if (match != null) at = match.end;
    return match;
  }

  List<String> _nodes() {
    final ids = [_node()];
    while (true) {
      _space();
      if (at >= text.length || text[at] != '&') return ids;
      at++;
      ids.add(_node());
    }
  }

  String _node() {
    _space();
    final id = _take(_id)?[0] ?? broken(text);
    final node = graph.node(id, group: group);
    final attributes = _take(_attributes);
    if (attributes != null) {
      final label = RegExp(
        r'label:\s*("[^"]*"|[^,]+)',
      ).firstMatch(attributes[1]!);
      if (label != null) node.label = cleanLabel(label[1]!);
      final shape = RegExp(r'shape:\s*([\w-]+)').firstMatch(attributes[1]!);
      node.shape = _namedShapes[shape?[1]] ?? node.shape;
    } else {
      _shape(node);
    }
    _take(_class);
    return id;
  }

  void _shape(GraphNode node) {
    for (final (opening, closing, shape) in _shapes) {
      if (!text.startsWith(opening, at)) continue;
      final start = at + opening.length;
      final quoted = RegExp(r'\s*"[^"]*"\s*').matchAsPrefix(text, start);
      final end = quoted?.end ?? _closing(start, opening, closing);
      if (end < 0 || !text.startsWith(closing, end)) continue;
      final label = cleanLabel(text.substring(start, end));
      if (label.isNotEmpty) node.label = label;
      node.shape = shape;
      at = end + closing.length;
      return;
    }
  }

  /// Where [closing] stands, past any pair of the same brackets inside.
  int _closing(int start, String opening, String closing) {
    var depth = 0;
    for (var i = start; i < text.length; i++) {
      if (depth == 0 && text.startsWith(closing, i)) return i;
      if (text[i] == opening[0] && opening != '>') depth++;
      if (text[i] == closing[closing.length - 1] && depth > 0) depth--;
    }
    return -1;
  }

  GraphEdge Function(String, String) _link() {
    _take(_edgeId);
    final full = _take(_fullLink);
    final m = full ?? _take(_textLink) ?? broken(text);
    final tail = _head(m[1]);
    late final String label;
    late final EdgeLine line;
    late final String head;
    late final int length;
    if (full != null) {
      label = cleanLabel(_take(_pipeLabel)?[1] ?? '');
      line = m[2] != null
          ? EdgeLine.solid
          : m[4] != null
          ? EdgeLine.thick
          : m[6] != null
          ? EdgeLine.dotted
          : EdgeLine.hidden;
      head = m[3] ?? m[5] ?? m[7] ?? '';
      final run = m[2] ?? m[4];
      length = run != null ? run.length - 1 : (m[6]?.length ?? 3) - 2;
    } else {
      label = cleanLabel(m[2] ?? m[5] ?? m[8]!);
      line = m[2] != null
          ? EdgeLine.solid
          : m[5] != null
          ? EdgeLine.thick
          : EdgeLine.dotted;
      head = m[4] ?? m[7] ?? m[10] ?? '';
      length = (m[3] ?? m[6] ?? m[9]!).length - 1;
    }
    return (a, b) => GraphEdge(
      a,
      b,
      label: label,
      line: line,
      tail: tail,
      head: _head(head),
      length: length.clamp(1, 6),
    );
  }

  EdgeHead _head(String? mark) => switch (mark) {
    '>' || '<' => EdgeHead.arrow,
    'x' => EdgeHead.cross,
    'o' => EdgeHead.dot,
    _ => EdgeHead.none,
  };
}
