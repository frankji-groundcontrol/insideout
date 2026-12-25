import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;

import 'rich_markdown_blocks.dart';
import 'rich_markdown_parse.dart';
import 'rich_markdown_selection.dart';

/// Markdown as people read it: headings, lists, tables, code, and Mermaid
/// diagrams and charts. The text may come from a model or another member, so
/// nothing in it loads by itself: a picture shows as a link.
class RichMarkdown extends StatefulWidget {
  const RichMarkdown(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  State<RichMarkdown> createState() => _RichMarkdownState();
}

class _RichMarkdownState extends State<RichMarkdown> {
  late List<md.Node> _nodes = parseMarkdown(widget.text);

  @override
  void didUpdateWidget(RichMarkdown old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _nodes = parseMarkdown(widget.text);
  }

  @override
  Widget build(BuildContext context) => MarkdownSelection(
    child: MarkdownBlocks(nodes: _nodes, style: widget.style),
  );
}
