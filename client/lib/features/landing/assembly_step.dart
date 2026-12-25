import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/ink_motion.dart';
import 'step_peek.dart';

class AssemblyStepData {
  const AssemblyStepData({
    required this.n,
    required this.titleKey,
    required this.bodyKey,
    required this.kind,
  });

  final int n;
  final String titleKey;
  final String bodyKey;
  final PeekKind kind;
}

class AssemblyStep extends StatelessWidget {
  const AssemblyStep({super.key, required this.data, this.flip = false});

  final AssemblyStepData data;
  final bool flip;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final wide = MediaQuery.sizeOf(context).width >= Cobalt.bpWide;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Cobalt.hue500,
                border: Border.all(
                  color: Cobalt.lightInk,
                  width: Cobalt.borderContainer,
                ),
              ),
              child: Text(
                '${data.n}',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: palette.btnFg,
                ),
              ),
            ),
            const SizedBox(width: Cobalt.space3),
            Text(
              l10n.t('landing.stepLabel', {'n': data.n}),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: Cobalt.space3),
        _StepTrack(current: data.n),
        const SizedBox(height: Cobalt.space4),
        Text(l10n.t(data.titleKey), style: theme.textTheme.headlineMedium),
        const SizedBox(height: Cobalt.space3),
        Text(l10n.t(data.bodyKey), style: theme.textTheme.bodyLarge),
      ],
    );
    final peek = StepPeek(kind: data.kind);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space6,
        vertical: Cobalt.space8,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: InkReveal(
                      whenVisible: true,
                      duration: const Duration(milliseconds: 650),
                      dy: 28,
                      child: flip ? peek : copy,
                    ),
                  ),
                  const SizedBox(width: 48),
                  Expanded(
                    child: InkReveal(
                      whenVisible: true,
                      delay: const Duration(milliseconds: 80),
                      duration: const Duration(milliseconds: 650),
                      dy: 28,
                      child: flip ? copy : peek,
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  InkReveal(
                    whenVisible: true,
                    duration: const Duration(milliseconds: 650),
                    dy: 28,
                    child: copy,
                  ),
                  const SizedBox(height: Cobalt.space6),
                  InkReveal(
                    whenVisible: true,
                    delay: const Duration(milliseconds: 80),
                    duration: const Duration(milliseconds: 650),
                    dy: 28,
                    child: peek,
                  ),
                ],
              ),
      ),
    );
  }
}

/// Squared 4-segment step meter replacing the repeated hero diagram.
class _StepTrack extends StatelessWidget {
  const _StepTrack({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 4; i++) ...[
            if (i > 1) const SizedBox(width: Cobalt.space1),
            Container(
              width: 28,
              height: 6,
              color: i == current
                  ? palette.brand
                  : i < current
                  ? palette.fgPrimary
                  : palette.strokeSubtle.withValues(alpha: 0.35),
            ),
          ],
        ],
      ),
    );
  }
}
