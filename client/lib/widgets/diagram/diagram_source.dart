/// A Mermaid text with the parts every type shares taken off: front matter,
/// `%%{init}%%` blocks, comments and accessibility lines.
class DiagramSource {
  DiagramSource._(this.header, this.lines, this.title);

  /// Laying out a diagram blocks the page, so an enormous one stays text.
  static const maxLength = 20000;
  static const maxNodes = 200;
  static const maxEdges = 400;

  factory DiagramSource.read(String source) {
    if (source.length > maxLength) throw const FormatException('Too long');
    var text = source
        .replaceAll('\r\n', '\n')
        .replaceAll('\t', '    ')
        .replaceAll(RegExp(r'%%\{[\s\S]*?\}%%'), '');
    String? title;
    final front = RegExp(
      r'^\s*---[ ]*\n([\s\S]*?)\n[ ]*---[ ]*(?:\n|$)',
    ).firstMatch(text);
    if (front != null) {
      text = text.substring(front.end);
      final line = RegExp(
        r'^title:\s*(.+)$',
        multiLine: true,
      ).firstMatch(front[1]!);
      if (line != null) title = cleanLabel(line[1]!);
    }
    text = text.replaceAll(
      RegExp(r'^\s*accDescr\s*\{[^}]*\}', multiLine: true),
      '',
    );
    final lines = [
      for (final line in text.split('\n'))
        if (line.trim().isNotEmpty &&
            !line.trimLeft().startsWith('%%') &&
            !RegExp(r'^\s*acc(Title|Descr)\s*:').hasMatch(line))
          line.trimRight().replaceAll(RegExp(r'(?<=\S) {2,}'), ' '),
    ];
    if (lines.isEmpty) throw const FormatException('Empty');
    return DiagramSource._(lines.first.trim(), lines.sublist(1), title);
  }

  /// The first line: the type, and what follows it.
  final String header;

  /// The rest, indentation kept, no blank lines.
  final List<String> lines;
  final String? title;

  late final kind = RegExp(r'^[\w-]+').stringMatch(header) ?? '';

  /// What the header says after the type.
  late final rest = header.substring(kind.length).trim();
}

Never broken(String what) => throw FormatException('Not understood', what);

void checkSize(int nodes, [int edges = 0]) {
  if (nodes > DiagramSource.maxNodes || edges > DiagramSource.maxEdges) {
    throw const FormatException('Too large');
  }
}

/// A label as it is read: quotes and markup off, `<br/>` and `\n` as a new
/// line, entities as their characters.
String cleanLabel(String raw) {
  var s = raw.trim();
  if (s.length > 1 && s.startsWith('"') && s.endsWith('"')) {
    s = s.substring(1, s.length - 1).trim();
  }
  if (s.length > 1 && s.startsWith('`') && s.endsWith('`')) {
    s = s.substring(1, s.length - 1).trim();
  }
  s = s
      .replaceAll(
        RegExp(r'\s*(?:<br\s*/?>|\\n)\s*', caseSensitive: false),
        '\n',
      )
      .replaceAll(
        RegExp(
          r'</?(?:b|i|u|em|strong|small|sub|sup|code|span|div|p)(?:\s[^>]*)?>',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll('**', '');
  return s.replaceAllMapped(RegExp(r'[#&](\w+|#\d+);'), (m) {
    final name = m[1]!.replaceFirst('#', '');
    final code = int.tryParse(name);
    if (code != null) {
      return code > 0 && code < 0xD800 ? String.fromCharCode(code) : m[0]!;
    }
    return const {
          'quot': '"',
          'amp': '&',
          'lt': '<',
          'gt': '>',
          'apos': "'",
          'nbsp': ' ',
          'colon': ':',
          'semi': ';',
        }[name] ??
        m[0]!;
  }).trim();
}
