import 'dart:math';

import 'package:flutter/rendering.dart';

/// Where in the Markdown [source] shown inside [box] the person tapped: at the
/// same words, or, where markup breaks them up, about as far down as the tap.
int sourceOffsetAt(RenderBox box, Offset tap, String source) {
  final at = box.globalToLocal(tap);
  final about = (at.dy / box.size.height * source.length).round().clamp(
    0,
    source.length,
  );
  final hits = BoxHitTestResult();
  box.hitTest(hits, position: at);
  for (final hit in hits.path) {
    final shown = hit.target;
    if (shown is! RenderParagraph) continue;
    final text = shown.text.toPlainText();
    final caret = shown.getPositionForOffset(shown.globalToLocal(tap)).offset;
    final from = max(0, caret - 12);
    final words = text.substring(from, min(text.length, caret + 12));
    if (words.trim().isEmpty) continue;
    final found = [
      for (final m in words.allMatches(source)) m.start + caret - from,
    ];
    if (found.isEmpty) continue;
    return found.reduce(
      (a, b) => (a - about).abs() <= (b - about).abs() ? a : b,
    );
  }
  return about;
}
