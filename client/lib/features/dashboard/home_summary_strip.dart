import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../theme/field_card.dart';
import 'dashboard_data.dart';

/// Four live KPI blocks summarizing Ideas, PRDs, Projects, and Attention
/// across all workspaces. 4-across on wide screens, 2×2 on tablet/phone.
class HomeSummaryStrip extends StatelessWidget {
  const HomeSummaryStrip({
    super.key,
    required this.summary,
    this.onTapIdeas,
    this.onTapPrds,
    this.onTapProjects,
    this.onTapAttention,
  });

  final DashboardSummary summary;
  final VoidCallback? onTapIdeas;
  final VoidCallback? onTapPrds;
  final VoidCallback? onTapProjects;
  final VoidCallback? onTapAttention;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final wide = MediaQuery.sizeOf(context).width >= Cobalt.bpWide;
    String count(int n, bool failed) => summary.loaded && !failed ? '$n' : '—';
    bool failed(HistoryKind kind) => summary.failed.contains(kind);
    final blocks = [
      _StatBlock(
        label: l10n.t('workspace.ideas'),
        value: count(summary.ideaCount, failed(HistoryKind.idea)),
        icon: Icons.lightbulb_outline,
        onTap: onTapIdeas,
      ),
      _StatBlock(
        label: l10n.t('workspace.prds'),
        value: count(summary.prdCount, failed(HistoryKind.prd)),
        icon: Icons.description_outlined,
        onTap: onTapPrds,
      ),
      _StatBlock(
        label: l10n.t('project.title'),
        value: count(summary.projectCount, failed(HistoryKind.update)),
        icon: Icons.account_tree_outlined,
        onTap: onTapProjects,
      ),
      _StatBlock(
        label: l10n.t('home.attention'),
        value: count(
          summary.attentionCount,
          summary.workFailed || failed(HistoryKind.update),
        ),
        icon: Icons.priority_high_outlined,
        highlight: summary.attentionCount > 0,
        onTap: onTapAttention,
      ),
    ];

    if (wide) {
      return Row(
        children: [
          for (var i = 0; i < blocks.length; i++) ...[
            if (i > 0) const SizedBox(width: Cobalt.space3),
            Expanded(child: blocks[i]),
          ],
        ],
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: blocks[0]),
            const SizedBox(width: Cobalt.space3),
            Expanded(child: blocks[1]),
          ],
        ),
        const SizedBox(height: Cobalt.space3),
        Row(
          children: [
            Expanded(child: blocks[2]),
            const SizedBox(width: Cobalt.space3),
            Expanded(child: blocks[3]),
          ],
        ),
      ],
    );
  }
}

class _StatBlock extends StatelessWidget {
  const _StatBlock({
    required this.label,
    required this.value,
    required this.icon,
    this.highlight = false,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final bool highlight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final theme = Theme.of(context);
    return FieldCard(
      onTap: onTap,
      color: highlight ? palette.surfaceSunken : palette.surfaceRaised,
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space4,
        vertical: Cobalt.space3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 16,
            color: highlight ? palette.brand : palette.fgMuted,
          ),
          const SizedBox(width: Cobalt.space2),
          Expanded(
            child: Text(
              label,
              style: eyebrow(context).copyWith(letterSpacing: 0.4),
              maxLines: 2, // "Needs attention" on a small phone
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: Cobalt.space2),
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: highlight ? palette.brand : palette.fgPrimary,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}
