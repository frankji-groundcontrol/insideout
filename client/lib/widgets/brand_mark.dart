import 'package:flutter/material.dart';

import '../theme/cobalt.dart';

/// InsideOut "Breakout Frame" brand mark (Option 1): a squared hollow frame
/// with a cobalt-500 block breaking out through the upper-right opening over
/// a zero-blur offset shadow. Ships distinct light and dark palettes so every
/// piece clears non-text contrast on both `surfaceBase` and `surfaceRaised`.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 24, this.dark});

  final double size;

  /// Optional theme override; defaults to the active [ThemeData.brightness].
  final bool? dark;

  static ({Color frameMain, Color frameAccent, Color block, Color shadow})
  colorsFor({required bool dark}) => dark
      ? (
          frameMain: Cobalt.hue50,
          frameAccent: Cobalt.hue500,
          block: Cobalt.hue500,
          shadow: Cobalt.hue200,
        )
      : (
          frameMain: Cobalt.hue950,
          frameAccent: Cobalt.hue700,
          block: Cobalt.hue500,
          shadow: Cobalt.hue950,
        );

  @override
  Widget build(BuildContext context) {
    final isDark = dark ?? (Theme.of(context).brightness == Brightness.dark);
    final colors = colorsFor(dark: isDark);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BreakoutFramePainter(
          frameMain: colors.frameMain,
          frameAccent: colors.frameAccent,
          block: colors.block,
          shadow: colors.shadow,
        ),
      ),
    );
  }
}

class _BreakoutFramePainter extends CustomPainter {
  const _BreakoutFramePainter({
    required this.frameMain,
    required this.frameAccent,
    required this.block,
    required this.shadow,
  });

  final Color frameMain;
  final Color frameAccent;
  final Color block;
  final Color shadow;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);

    final mainPaint = Paint()..color = frameMain;
    final accentPaint = Paint()..color = frameAccent;

    // Left vertical arm (full height of the outer frame).
    canvas.drawRect(const Rect.fromLTWH(10, 22, 12, 68), mainPaint);
    // Bottom horizontal arm (full width of the outer frame).
    canvas.drawRect(const Rect.fromLTWH(10, 78, 68, 12), mainPaint);
    // Top horizontal accent arm stopping before the upper-right opening.
    canvas.drawRect(const Rect.fromLTWH(22, 22, 29, 12), accentPaint);
    // Right vertical accent arm stopping below the upper-right opening.
    canvas.drawRect(const Rect.fromLTWH(66, 49, 12, 29), accentPaint);

    // Zero-blur offset shadow/plate behind the emerging block.
    canvas.drawRect(
      const Rect.fromLTWH(56, 17, 28, 28),
      Paint()..color = shadow,
    );
    // Cobalt-500 block breaking out through the upper-right corner.
    canvas.drawRect(
      const Rect.fromLTWH(63, 10, 28, 28),
      Paint()..color = block,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BreakoutFramePainter old) =>
      old.frameMain != frameMain ||
      old.frameAccent != frameAccent ||
      old.block != block ||
      old.shadow != shadow;
}
