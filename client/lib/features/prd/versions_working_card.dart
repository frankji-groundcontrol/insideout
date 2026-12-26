import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import 'audience_selector.dart';
import 'gap_line.dart';

/// The text as it is now: how ready it is for one audience, and the action
/// that commits it. Apart from the committed versions below it, whose open
/// items are their own.
class WorkingVersionCard extends StatelessWidget {
  const WorkingVersionCard({
    super.key,
    required this.prdId,
    required this.readiness,
    required this.audience,
    required this.onAudience,
    required this.onCommit,
  });

  final String prdId;
  final PrdReadiness? readiness;
  final String audience;
  final void Function(String audience) onAudience;
  final VoidCallback? onCommit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final ar = readiness?.audiences[audience];
    return FieldCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.t('versions.workingNow'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: Cobalt.space3),
          if (readiness != null)
            AudienceSelector(
              audiences: versionAudiences,
              selected: audience,
              onSelected: onAudience,
              labels: (a) => l10n.t('versions.audience.$a'),
              alignment: WrapAlignment.start,
            ),
          if (ar != null) ...[
            const SizedBox(height: Cobalt.space4),
            Text(
              l10n.t(ar.ready ? 'versions.ready' : 'versions.notReady'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: Cobalt.space2),
            for (final gap in ar.gaps) GapLine(gap: gap, audience: audience),
          ],
          const SizedBox(height: Cobalt.space4),
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (onCommit != null)
                BlockButton(
                  key: const Key('commit-now'),
                  label: l10n.t('versions.commitNow'),
                  icon: Icons.verified_outlined,
                  onPressed: onCommit,
                ),
              BlockButton(
                label: l10n.t('prd.backToPrd'),
                variant: BlockButtonVariant.secondary,
                size: BlockButtonSize.sm,
                onPressed: () => context.go('/prd/$prdId'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
