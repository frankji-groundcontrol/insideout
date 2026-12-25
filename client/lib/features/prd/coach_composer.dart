import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';

/// Raised composer block: serif input on a cast field, focus edge in cobalt,
/// square send block beside it. A null [onSend] blocks sending, never typing.
/// With a physical keyboard Enter sends and Shift+Enter adds a line; on Android
/// and iOS, their browsers included, Enter adds a line.
class CoachComposer extends StatefulWidget {
  const CoachComposer({
    super.key,
    required this.controller,
    required this.hint,
    required this.onSend,
    required this.sendTooltip,
    this.onAttach,
    this.attachTooltip,
  });

  final TextEditingController controller;
  final String hint;
  final VoidCallback? onSend;
  final String sendTooltip;

  /// Opens the picture picker; null shows no button for it.
  final VoidCallback? onAttach;
  final String? attachTooltip;

  @override
  State<CoachComposer> createState() => _CoachComposerState();
}

class _CoachComposerState extends State<CoachComposer> {
  final node = FocusNode();

  @override
  void initState() {
    super.initState();
    node.addListener(_repaint);
    // Not autofocus, which yields to the button that opened the chat.
    if (!_touch) _takeFocus();
  }

  static bool get _touch =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  void _submit(String _) {
    // Flutter reports Shift+Enter as the same action, without the line break.
    if (HardwareKeyboard.instance.isShiftPressed) return _addLine();
    widget.onSend?.call();
  }

  void _send() {
    widget.onSend?.call();
    if (!_touch) _takeFocus();
  }

  /// Puts the cursor in the box. It gives the focus up first: under a screen
  /// reader the browser's focus may be on a button while Flutter still counts the
  /// box as focused, and asking again would change nothing.
  void _takeFocus() {
    node.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) node.requestFocus();
    });
  }

  void _addLine() {
    final value = widget.controller.value;
    final at = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    widget.controller.value = TextEditingValue(
      text: value.text.replaceRange(at.start, at.end, '\n'),
      selection: TextSelection.collapsed(offset: at.start + 1),
    );
  }

  void _repaint() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    node
      ..removeListener(_repaint)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final style = cobaltSerif(palette, size: 17.5, weight: FontWeight.w400);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (widget.onAttach != null) ...[
          BlockIconButton(
            icon: Icons.add_photo_alternate,
            tooltip: widget.attachTooltip,
            onPressed: widget.onAttach,
          ),
          const SizedBox(width: Cobalt.space2),
        ],
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Cobalt.space3,
              vertical: Cobalt.space2,
            ),
            decoration: BoxDecoration(
              color: palette.surfaceRaised,
              border: Border.all(
                color: node.hasFocus ? palette.brand : palette.strokeSubtle,
                width: Cobalt.borderContainer,
              ),
              boxShadow: cast(Theme.of(context).brightness),
            ),
            child: TextField(
              controller: widget.controller,
              focusNode: node,
              // Not "send": after it Flutter opens the keyboard connection
              // anew, and under a screen reader the box then loses the focus.
              textInputAction: _touch ? null : TextInputAction.unspecified,
              onSubmitted: _touch ? null : _submit,
              minLines: 1,
              maxLines: 4,
              style: style,
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: style.copyWith(color: palette.fgMuted),
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
        const SizedBox(width: Cobalt.space2),
        BlockIconButton(
          icon: Icons.send,
          tooltip: widget.sendTooltip,
          onPressed: widget.onSend == null ? null : _send,
        ),
      ],
    );
  }
}
