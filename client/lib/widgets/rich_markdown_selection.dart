import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContent;

import '../theme/block_focus.dart';

/// Makes the text under it selectable with a mouse or a long press, unless it
/// sits in a block that acts on a tap (a PRD section opens its editor): the
/// selection would swallow that tap. A list puts one around itself: the texts in
/// it then join that one, since in a browser each has a view of its own, which
/// Flutter still measures after a fast scroll has removed it.
class MarkdownSelection extends StatefulWidget {
  const MarkdownSelection({super.key, required this.child});

  final Widget child;

  @override
  State<MarkdownSelection> createState() => _MarkdownSelectionState();
}

class _MarkdownSelectionState extends State<MarkdownSelection> {
  // Text is not a control, so Tab goes past it.
  final _focus = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      context.findAncestorWidgetOfExactType<BlockFocus>() != null
      ? widget.child
      : SelectionContainer.maybeOf(context) != null
      ? SelectionLines(child: widget.child)
      : SelectionArea(
          focusNode: _focus,
          child: SelectionLines(child: widget.child),
        );
}

/// Copies each text under it on its own line. Flutter alone would run a
/// heading, its paragraph and the cells of a table together.
class SelectionLines extends StatefulWidget {
  const SelectionLines({super.key, required this.child});

  final Widget child;

  @override
  State<SelectionLines> createState() => _SelectionLinesState();
}

class _SelectionLinesState extends State<SelectionLines> {
  final _delegate = _LinesDelegate();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer.maybeOf(context) == null
      ? widget.child
      : SelectionContainer(delegate: _delegate, child: widget.child);
}

class _LinesDelegate extends StaticSelectionContainerDelegate {
  @override
  SelectedContent? getSelectedContent() {
    final lines = [
      for (final selectable in selectables)
        ?selectable.getSelectedContent()?.plainText,
    ];
    return lines.isEmpty ? null : SelectedContent(plainText: lines.join('\n'));
  }
}
