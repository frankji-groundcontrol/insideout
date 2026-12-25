import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/widgets/brand_mark.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final (label, dark, palette) in [
    ('light', false, Cobalt.light),
    ('dark', true, Cobalt.dark),
  ]) {
    test('BrandMark $label palette clears 3:1 on base and raised grounds', () {
      final colors = BrandMark.colorsFor(dark: dark);
      final parts = {
        'frameMain': colors.frameMain,
        'frameAccent': colors.frameAccent,
        'block': colors.block,
        'shadow': colors.shadow,
      };
      for (final entry in parts.entries) {
        for (final ground in [palette.surfaceBase, palette.surfaceRaised]) {
          final ratio = _contrast(entry.value, ground);
          expect(
            ratio,
            greaterThanOrEqualTo(3.0),
            reason:
                '$label ${entry.key} (${entry.value}) is only '
                '${ratio.toStringAsFixed(2)}:1 on $ground',
          );
        }
      }
      // The breakout shadow plate must also separate from the front block.
      expect(_contrast(colors.shadow, colors.block), greaterThanOrEqualTo(2.0));
    });
  }
}
