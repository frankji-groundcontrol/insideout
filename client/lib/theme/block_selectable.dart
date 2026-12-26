import 'package:flutter/material.dart';

/// Text to select and copy. `SelectableText` is an empty, disabled box to a
/// screen reader on the web; this one is read like any other text.
class BlockSelectable extends StatelessWidget {
  const BlockSelectable(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) =>
      SelectionArea(child: Text(text, style: style));
}
