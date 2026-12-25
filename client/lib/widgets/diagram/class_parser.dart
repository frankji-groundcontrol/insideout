import 'diagram_source.dart';
import 'graph_model.dart';

/// Reads a `classDiagram`.
DiagramGraph parseClasses(DiagramSource source) {
  final parser = _ClassParser();
  source.lines.map((l) => l.trim()).forEach(parser.read);
  if (parser.node != null || parser.namespace != null) {
    broken('block without }');
  }
  return parser.graph..close();
}

const _name = r'(`[^`]+`|[^\s:"<>|*{}`\[\].-]+(?:\.[^\s:"<>|*{}`\[\].-]+)*)';
final _relation = RegExp(
  '^$_name\\s*(?:"([^"]*)")?\\s*'
  r'(<\||[*o<](?=[-.])|\(\)(?=[-.]))?(--|\.\.)(\|>|[*>]|o(?=[\s"])|\(\))?'
  '\\s*(?:"([^"]*)")?\\s*$_name(?::::[\\w-]+)?\\s*(?::\\s*(.*))?\$',
);
final _class = RegExp(
  '^class\\s+$_name\\s*(?:\\["?([^\\]"]*)"?\\])?(?::::[\\w-]+)?\\s*(\\{)?(.*?)(\\})?\$',
);
final _member = RegExp('^$_name\\s*:\\s*(.+)\$');
final _tag = RegExp('^<<\\s*([^>]+?)\\s*>>\\s*$_name?\$');
final _ignored = RegExp(
  r'^(?:classDef|style|cssClass|click|link|callback|note)\s',
);

class _ClassParser {
  final graph = DiagramGraph();

  /// The class whose braces are open.
  GraphNode? node;
  String? namespace;
  var _rows = 0;

  void read(String line) {
    if (node case final open?) {
      if (line == '}') {
        node = null;
      } else {
        _addMember(open, line);
      }
      return;
    }
    if (_ignored.hasMatch(line)) return;
    if (line == '}' && namespace != null) {
      namespace = null;
    } else if (RegExp(r'^namespace\s+([^\s{]+)\s*\{$').firstMatch(line)
        case final m?) {
      namespace = graph.open('namespace ${m[1]}', m[1]!, null).id;
    } else if (line.startsWith('direction ')) {
      graph.direction =
          graphDirection(line.substring(10).trim()) ?? graph.direction;
    } else if (_class.firstMatch(line) case final m?) {
      _open(m);
    } else if (_relation.firstMatch(line) case final m?) {
      _link(m);
    } else if (_tag.firstMatch(line) case final m? when m[2] != null) {
      _node(m[2]!).tag = m[1]!;
    } else if (_member.firstMatch(line) case final m?) {
      _addMember(_node(m[1]!), m[2]!);
    } else {
      broken(line);
    }
  }

  void _open(RegExpMatch m) {
    final opened = _node(m[1]!);
    if (m[2] != null) opened.label = cleanLabel(m[2]!);
    final body = m[4]!.trim();
    if (m[3] == null && (body.isNotEmpty || m[5] != null)) broken(m[0]!);
    for (final member in body.split(';')) {
      if (member.trim().isNotEmpty) _addMember(opened, member.trim());
    }
    if (m[3] != null && m[5] == null) node = opened;
  }

  GraphNode _node(String raw) {
    final name = raw.replaceAll('`', '');
    final id = name.split('~').first;
    final node = graph.node(id, group: namespace);
    if (name != id && node.label == id) node.label = _generic(name);
    return node..sections ??= [[], []];
  }

  /// `List~int~` is `List<int>`.
  String _generic(String text) =>
      text.replaceAllMapped(RegExp(r'~([^~]*)~'), (m) => '<${m[1]}>');

  void _addMember(GraphNode node, String text) {
    if (_tag.firstMatch(text) case final m?) {
      node.tag = m[1]!;
      return;
    }
    checkSize(0, ++_rows);
    final method = text.contains('(');
    node.sections![method ? 1 : 0].add([_generic(cleanLabel(text))]);
  }

  void _link(RegExpMatch m) => graph.link(
    GraphEdge(
      _node(m[1]!).id,
      _node(m[7]!).id,
      fromLabel: cleanLabel(m[2] ?? ''),
      tail: _head(m[3]),
      line: m[4] == '--' ? EdgeLine.solid : EdgeLine.dotted,
      head: _head(m[5]),
      toLabel: cleanLabel(m[6] ?? ''),
      label: cleanLabel(m[8] ?? ''),
    ),
  );

  EdgeHead _head(String? mark) => switch (mark) {
    '<|' || '|>' => EdgeHead.triangle,
    '*' => EdgeHead.diamond,
    'o' => EdgeHead.hollowDiamond,
    '<' || '>' => EdgeHead.arrow,
    '()' => EdgeHead.dot,
    _ => EdgeHead.none,
  };
}
