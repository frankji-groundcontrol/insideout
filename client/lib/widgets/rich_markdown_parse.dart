import 'package:markdown/markdown.dart' as md;

/// Set on a `pre` element whose closing fence has arrived.
const closedFence = 'closed';

/// [text] as a tree of GitHub-flavoured Markdown. HTML stays the text it is,
/// and entities are decoded here, once.
List<md.Node> parseMarkdown(String text) {
  try {
    return md.Document(
      blockSyntaxes: const [_FenceSyntax()],
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    ).parse(text);
  } catch (_) {
    // The text is somebody else's: one the parser trips over is still shown.
    return [md.Text(text)];
  }
}

/// The parser accepts a fence that never closes, as it must, but does not say
/// so; a diagram still streaming in has to wait for its last line.
class _FenceSyntax extends md.FencedCodeBlockSyntax {
  const _FenceSyntax();

  static final _marker = RegExp(r'^ *(`{3,}|~{3,})');
  static final _closing = RegExp(r'^ {0,3}(`{3,}|~{3,})[ \t]*$');

  @override
  md.Node parse(md.BlockParser parser) {
    final opening = parser.current;
    final node = super.parse(parser) as md.Element;
    // An unclosed fence always runs to the end of its container.
    final last = parser.lines.last;
    final marker = _marker.firstMatch(opening.content)![1]!;
    final closed =
        !parser.isDone ||
        (!identical(last, opening) &&
            (_closing.firstMatch(last.content)?[1]?.startsWith(marker) ??
                false));
    if (closed) node.attributes[closedFence] = '';
    return node;
  }
}
