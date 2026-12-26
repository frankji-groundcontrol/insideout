import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import 'versions_commit_details.dart';
import 'versions_gap_text.dart';

class VersionFrontCard extends StatelessWidget {
  const VersionFrontCard({
    super.key,
    required this.prdId,
    required this.commit,
    required this.readiness,
    required this.audience,
    required this.onCommit,
  });

  final String prdId;
  final PrdCommit? commit;
  final PrdReadiness? readiness;
  final String audience;
  final VoidCallback? onCommit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final ar = readiness?.audiences[audience];
    return FieldCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const BlockIconWell(icon: Icons.verified, size: 40, iconSize: 20),
              const SizedBox(width: Cobalt.space3),
              if (commit == null)
                Expanded(
                  child: Text(
                    l10n.t('versions.empty'),
                    style: theme.textTheme.headlineSmall,
                  ),
                )
              else ...[
                Text(
                  '${commit!.revision}',
                  style: theme.textTheme.headlineLarge,
                ),
                const SizedBox(width: Cobalt.space3),
                Expanded(
                  child: Text(
                    commit!.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: Cobalt.space4),
          // The readiness list and the commit details flex and scroll inside
          // the card so a long gap list can never push the Commit action off
          // the fanned stack.
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (ar != null) ..._gaps(context, ar),
                  if (commit != null) CommitDetails(commit: commit!),
                ],
              ),
            ),
          ),
          const SizedBox(height: Cobalt.space4),
          Divider(
            height: Cobalt.borderDivider,
            thickness: Cobalt.borderDivider,
            color: palette.strokeSubtle,
          ),
          const SizedBox(height: Cobalt.space4),
          _footer(context),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return Wrap(
      spacing: Cobalt.space2,
      runSpacing: Cobalt.space2,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if ((commit?.committedByName ?? '').isNotEmpty)
          Text(commit!.committedByName!, style: theme.textTheme.bodySmall),
        Wrap(
          spacing: Cobalt.space2,
          runSpacing: Cobalt.space2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            BlockButton(
              label: l10n.t('prd.backToPrd'),
              variant: BlockButtonVariant.secondary,
              size: BlockButtonSize.sm,
              onPressed: () => context.go('/prd/$prdId'),
            ),
            if (onCommit != null)
              BlockButton(
                key: const Key('commit-now'),
                label: l10n.t('versions.commitNow'),
                icon: Icons.verified_outlined,
                onPressed: onCommit,
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _gaps(BuildContext context, AudienceReadiness ar) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return [
      Text(
        ar.ready ? l10n.t('versions.ready') : l10n.t('versions.notReady'),
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: Cobalt.space2),
      for (final g in ar.gaps)
        Padding(
          padding: const EdgeInsets.only(bottom: Cobalt.space2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: Cobalt.space2),
                child: _GapMark(blocking: g.priority == 'must_clarify_now'),
              ),
              const SizedBox(width: Cobalt.space2),
              Expanded(
                child: Text(
                  '${l10n.t('prd.sections.${g.section}')} — ${gapReason(l10n, audience, g)}',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
    ];
  }
}

/// Square status mark — the decree replaces the round check/uncheck glyphs.
class _GapMark extends StatelessWidget {
  const _GapMark({required this.blocking});

  final bool blocking;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return Container(
      width: Cobalt.space2,
      height: Cobalt.space2,
      color: blocking ? palette.brand : palette.strokeStrong,
    );
  }
}
