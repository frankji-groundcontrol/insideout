import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;

import '../theme/cobalt.dart';
import 'rich_markdown_code.dart';
import 'rich_markdown_inline.dart';
import 'rich_markdown_table.dart';

const _blockTags = {
  ...{'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'hr'},
  ...{'ul', 'ol', 'blockquote', 'pre', 'table', 'section'},
};

/// Blocks one under the other. Between them there may be loose text: a tight
/// list holds its words without a paragraph around them.
class MarkdownBlocks extends StatelessWidget {
  const MarkdownBlocks({
    super.key,
    required this.nodes,
    required this.style,
    this.depth = 0,
    this.spacing = Cobalt.space3,
  });

  final List<md.Node> nodes;
  final TextStyle style;

  /// How many lists and quotes this sits in.
  final int depth;
  final double spacing;

  /// Further in than this nothing is indented, or no width would be left.
  static const _maxIndents = 6;

  Widget _text(List<md.Node> nodes) =>
      MarkdownInline(nodes: nodes, style: style);

  Widget _inner(md.Element node, {double spacing = Cobalt.space3}) =>
      MarkdownBlocks(
        nodes: node.children ?? const [],
        style: style,
        depth: depth + 1,
        spacing: spacing,
      );

  Widget _heading(md.Element node) {
    final level = int.parse(node.tag.substring(1));
    final scale = switch (level) {
      1 => 1.35,
      2 => 1.2,
      3 => 1.1,
      _ => 1.0,
    };
    return Semantics(
      header: true,
      headingLevel: level,
      child: MarkdownInline(
        nodes: node.children ?? const [],
        style: style.copyWith(
          fontSize: style.fontSize! * scale,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
    );
  }

  Widget _quote(BuildContext context, md.Element node) => depth >= _maxIndents
      ? _inner(node)
      : Container(
          padding: const EdgeInsets.only(left: Cobalt.space3),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: Cobalt.of(context).strokeStrong,
                width: Cobalt.borderContainer,
              ),
            ),
          ),
          child: _inner(node),
        );

  Widget _block(BuildContext context, md.Element node) => switch (node.tag) {
    'p' => _text(node.children ?? const []),
    'ul' || 'ol' => _MarkdownList(
      node: node,
      style: style,
      item: (item) => _inner(item, spacing: Cobalt.space1),
      indented: depth < _maxIndents,
    ),
    'blockquote' => _quote(context, node),
    'pre' => MarkdownCode(node: node),
    'table' => MarkdownTable(node: node, style: style),
    'hr' => Divider(
      height: Cobalt.borderDivider,
      thickness: Cobalt.borderDivider,
      color: Cobalt.of(context).strokeSubtle,
    ),
    'section' => _inner(node),
    _ => _heading(node),
  };

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    var loose = <md.Node>[];
    void flush() {
      if (loose.isNotEmpty) children.add(_text(loose));
      loose = [];
    }

    for (final node in nodes) {
      if (node is md.Element && _blockTags.contains(node.tag)) {
        flush();
        children.add(_block(context, node));
      } else if (loose.isNotEmpty ||
          node is md.Element ||
          node.textContent.trim().isNotEmpty) {
        // The parser puts a line break before words that follow a block.
        loose.add(node);
      }
    }
    flush();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: spacing,
      children: children,
    );
  }
}

class _MarkdownList extends StatelessWidget {
  const _MarkdownList({
    required this.node,
    required this.style,
    required this.item,
    required this.indented,
  });

  final md.Element node;
  final TextStyle style;
  final Widget Function(md.Element item) item;
  final bool indented;

  /// The checkbox of a task, which sits before its words, in a paragraph or
  /// not; null for any other item.
  static bool? _checked(md.Element item) {
    var first = item.children?.firstOrNull;
    if (first is md.Element && first.tag == 'p') {
      first = first.children?.firstOrNull;
    }
    return first is md.Element && first.tag == 'input'
        ? first.attributes.containsKey('checked')
        : null;
  }

  Widget _marker(BuildContext context, md.Element item, int? number) {
    final checked = _checked(item);
    if (checked == null) {
      return Text(number == null ? '•' : '$number.', style: style);
    }
    return Semantics(
      checked: checked,
      child: Text.rich(
        // In a line of text, so that it sits on the height of the words.
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Icon(
            checked ? Icons.check_box : Icons.check_box_outline_blank,
            size: style.fontSize,
            color: checked ? Cobalt.of(context).fgBrand : style.color,
          ),
        ),
        style: style,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = (node.children ?? const []).whereType<md.Element>().toList();
    final start = node.tag == 'ol'
        ? int.parse(node.attributes['start'] ?? '1')
        : null;
    final digits = start == null ? 1 : '${start + items.length}'.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: Cobalt.space1,
      children: [
        for (final (i, li) in items.indexed)
          if (!indented)
            item(li)
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Not copied with the words: it would get a line of its own.
                SelectionContainer.disabled(
                  child: Container(
                    constraints: BoxConstraints(
                      minWidth: style.fontSize! * (0.6 * digits + 0.7),
                    ),
                    padding: const EdgeInsets.only(right: Cobalt.space2),
                    child: _marker(
                      context,
                      li,
                      start == null ? null : start + i,
                    ),
                  ),
                ),
                Expanded(child: item(li)),
              ],
            ),
      ],
    );
  }
}
