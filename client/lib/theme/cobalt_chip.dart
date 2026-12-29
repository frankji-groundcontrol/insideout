import 'package:flutter/material.dart';

import 'cobalt.dart';

enum ShadeTone { locked, pending, progress, done, neutral, danger }

/// Cobalt-shade chip with distinct tone micro-icons and high-contrast borders
/// so done/validated, danger, locked, and pending never collapse into identical
/// pixels in dark or light mode.
class ShadeChip extends StatelessWidget {
  const ShadeChip({
    super.key,
    required this.label,
    required this.tone,
    this.compact = true,
  });

  final String label;
  final ShadeTone tone;
  final bool compact;

  static ShadeTone fromStatus(String status) {
    return switch (status) {
      'done' => ShadeTone.done,
      'validated' => ShadeTone.done,
      'in_progress' => ShadeTone.progress,
      'locked' => ShadeTone.locked,
      _ => ShadeTone.pending,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg, border, icon) = switch (tone) {
      ShadeTone.done => (
        palette.statusSuccessBg,
        palette.statusSuccessFg,
        palette.strokeStrong,
        Icons.check,
      ),
      ShadeTone.progress => (
        palette.brand,
        palette.btnFg,
        isDark ? palette.fgBrand : Cobalt.lightInk,
        Icons.play_arrow,
      ),
      ShadeTone.locked => (
        palette.statusNeutralBg,
        palette.statusNeutralFg,
        palette.strokeSubtle,
        Icons.pause,
      ),
      ShadeTone.pending => (
        palette.statusNeutralBg,
        palette.statusNeutralFg,
        palette.strokeSubtle,
        null,
      ),
      ShadeTone.neutral => (
        palette.statusNeutralBg,
        palette.statusNeutralFg,
        palette.strokeSubtle,
        null,
      ),
      ShadeTone.danger => (
        isDark ? Cobalt.warnAmber : palette.statusWarnBg,
        Cobalt.lightInk,
        Cobalt.lightInk,
        Icons.warning_amber_rounded,
      ),
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? Cobalt.space2 : Cobalt.space3,
        vertical: Cobalt.space1,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Cobalt.radiusPill),
        border: Border.all(color: border, width: Cobalt.borderContainer),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Square status mark — the Cobalt-Neo block language (dots are blocks now).
class ShadeMark extends StatelessWidget {
  const ShadeMark({super.key, required this.status, this.size = 10});

  final String status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final color = switch (status) {
      'done' => palette.statusSuccessFg,
      'validated' => palette.statusSuccessFg,
      'in_progress' => palette.brand,
      'locked' => palette.statusNeutralFg,
      _ => palette.strokeStrong,
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color),
    );
  }
}
