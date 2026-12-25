import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:provider/provider.dart';

import '../session/appearance.dart';
import '../theme/block_chrome.dart';
import '../theme/cobalt.dart';
import 'diagram/diagram_view.dart';
import 'rich_markdown_parse.dart';

/// A code block, or the diagram a finished `mermaid` one describes.
class MarkdownCode extends StatelessWidget {
  const MarkdownCode({super.key, required this.node});

  final md.Element node;

  /// Laying a diagram out blocks the page, so an enormous one stays text.
  static const _maxDiagram = 20000;

  @override
  Widget build(BuildContext context) {
    final code = node.textContent.trimRight();
    final first = node.children?.firstOrNull;
    final language = first is md.Element ? first.attributes['class'] : null;
    if (language?.toLowerCase() == 'language-mermaid' &&
        node.attributes.containsKey(closedFence) &&
        code.length <= _maxDiagram) {
      return DiagramView(source: code);
    }
    final palette = Cobalt.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Cobalt.space3),
      decoration: BoxDecoration(
        color: palette.surfaceRaised,
        border: Border.all(
          color: palette.strokeSubtle,
          width: Cobalt.borderDivider,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Text(
                code,
                softWrap: false,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                  height: 1.45,
                  color: palette.fgPrimary,
                ),
              ),
            ),
          ),
          const SizedBox(width: Cobalt.space2),
          BlockIconButton(
            icon: Icons.copy,
            tooltip: context.watch<Appearance>().t('common.copy'),
            onPressed: () => Clipboard.setData(ClipboardData(text: code)),
          ),
        ],
      ),
    );
  }
}
