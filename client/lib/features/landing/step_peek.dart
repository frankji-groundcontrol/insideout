import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../theme/cobalt_theme.dart';
import '../../theme/field_card.dart';
import 'step_peek_delivery.dart';

enum PeekKind { idea, prd, roadmap, shipped }

/// Concrete sample artifact showing what each onboarding step produces,
/// following one continuous example ("Offline reading mode").
class StepPeek extends StatelessWidget {
  const StepPeek({super.key, required this.kind});

  final PeekKind kind;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return FieldCard(
      padding: const EdgeInsets.all(Cobalt.space4),
      child: switch (kind) {
        PeekKind.idea => _IdeaPeek(palette: palette),
        PeekKind.prd => _PrdPeek(palette: palette),
        PeekKind.roadmap => RoadmapPeek(palette: palette),
        PeekKind.shipped => ShippedPeek(palette: palette),
      },
    );
  }
}

class _IdeaPeek extends StatelessWidget {
  const _IdeaPeek({required this.palette});

  final Cobalt palette;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 8, height: 8, color: palette.brand),
            const SizedBox(width: Cobalt.space2),
            Expanded(
              child: Text(
                l10n.t('landing.peekIdeaEyebrow').toUpperCase(),
                style: eyebrow(context),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: Cobalt.space2),
            ShadeChip(
              label: l10n.t('idea.status.inbox'),
              tone: ShadeTone.neutral,
            ),
          ],
        ),
        const SizedBox(height: Cobalt.space3),
        Text(
          l10n.t('landing.peekIdeaTitle'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: Cobalt.space2),
        Text(
          l10n.t('landing.peekIdeaBody'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: palette.fgSecondary,
          ),
        ),
        const SizedBox(height: Cobalt.space3),
        Text(
          l10n.t('landing.peekIdeaHint'),
          style: theme.textTheme.bodySmall?.copyWith(color: palette.fgMuted),
        ),
      ],
    );
  }
}

class _PrdPeek extends StatelessWidget {
  const _PrdPeek({required this.palette});

  final Cobalt palette;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Cobalt.space3,
              vertical: Cobalt.space2,
            ),
            decoration: BoxDecoration(
              color: palette.surfaceSunken,
              border: Border.all(
                color: palette.strokeSubtle,
                width: Cobalt.borderDivider,
              ),
            ),
            child: Text(
              l10n.t('landing.peekPrdCoach'),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: Cobalt.serif,
                fontFamilyFallback: Cobalt.serifFallback,
                color: palette.fgPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(height: Cobalt.space2),
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Cobalt.space3,
              vertical: Cobalt.space2,
            ),
            color: palette.btn,
            child: Text(
              l10n.t('landing.peekPrdReply'),
              style: theme.textTheme.bodySmall?.copyWith(color: palette.btnFg),
            ),
          ),
        ),
        const SizedBox(height: Cobalt.space3),
        Container(
          padding: const EdgeInsets.all(Cobalt.space3),
          decoration: BoxDecoration(
            border: Border.all(
              color: palette.strokeSubtle,
              width: Cobalt.borderContainer,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.t('landing.peekPrdTitle'),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(width: Cobalt.space2),
                  BlockTag(
                    label: l10n.t('landing.peekPrdDraft'),
                    color: palette.brand,
                  ),
                ],
              ),
              const SizedBox(height: Cobalt.space2),
              Text(
                l10n.t('landing.peekPrdGoal'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.fgPrimary,
                ),
              ),
              const SizedBox(height: Cobalt.space1),
              Text(
                l10n.t('landing.peekPrdQuestion'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.fgMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
