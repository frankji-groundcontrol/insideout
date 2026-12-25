import 'package:flutter/material.dart';

/// The chat over what stands below it. [below] is told how tall a text there
/// may be: a quarter of the panel, less in a low window, so that the chat stays
/// in sight.
class CoachPanelLayout extends StatelessWidget {
  const CoachPanelLayout({
    super.key,
    required this.transcript,
    required this.below,
  });

  final Widget transcript;
  final List<Widget> Function(double maxText) below;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque, // a picture may be dropped anywhere on it
    child: LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          Expanded(child: transcript),
          ...below(box.maxHeight * (box.maxHeight < 360 ? 0.15 : 0.25)),
        ],
      ),
    ),
  );
}
