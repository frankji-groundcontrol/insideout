import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../theme/field_card.dart';
import 'dashboard_data.dart';

/// Dynamic "Start here" card that picks the single best next action from real
/// workspace data and pairs it with a clickable 3-step loop shortcut strip.
class HomeStartCard extends StatelessWidget {
  const HomeStartCard({
    super.key,
    required this.workspaces,
    required this.summary,
    required this.onCreateWorkspace,
    required this.onCapture,
    required this.onOpenWorkspace,
    required this.onOpenIdeas,
    required this.onOpenPrd,
    required this.onOpenProject,
  });

  final List<Workspace> workspaces;
  final DashboardSummary summary;
  final VoidCallback onCreateWorkspace;
  final VoidCallback onCapture;
  final void Function(Workspace w) onOpenWorkspace;
  final void Function(String workspaceId) onOpenIdeas;
  final void Function(String prdId) onOpenPrd;
  final void Function(String projectId) onOpenProject;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final stacked = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow;
    final rec = _recommend(l10n);
    final firstWs = workspaces.isEmpty ? null : workspaces.first;

    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rec.title,
          style: theme.textTheme.titleLarge,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: Cobalt.space1),
        Text(
          rec.body,
          style: theme.textTheme.bodySmall?.copyWith(
            color: palette.fgSecondary,
          ),
        ),
      ],
    );
    final cta = BlockButton(
      label: rec.cta,
      icon: Icons.arrow_forward,
      expand: stacked,
      onPressed: rec.action,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.t('home.startEyebrow').toUpperCase(), style: eyebrow(context)),
        const SizedBox(height: Cobalt.space3),
        FieldCard(
          color: palette.surfaceSunken,
          padding: const EdgeInsets.all(Cobalt.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stacked) ...[
                copy,
                const SizedBox(height: Cobalt.space4),
                cta,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: copy),
                    const SizedBox(width: Cobalt.space4),
                    cta,
                  ],
                ),
              const SizedBox(height: Cobalt.space4),
              Divider(
                height: 1,
                thickness: Cobalt.borderDivider,
                color: palette.strokeSubtle.withValues(alpha: 0.45),
              ),
              const SizedBox(height: Cobalt.space3),
              Wrap(
                spacing: Cobalt.space2,
                runSpacing: Cobalt.space2,
                children: [
                  _StepChip(
                    number: '1',
                    label: l10n.t('home.pathCapture'),
                    onTap: firstWs == null
                        ? onCreateWorkspace
                        : () => onOpenIdeas(firstWs.id),
                  ),
                  _StepChip(
                    number: '2',
                    label: l10n.t('home.pathPrd'),
                    onTap: summary.latestPrd != null
                        ? () => onOpenPrd(summary.latestPrd!.id)
                        : firstWs == null
                        ? onCreateWorkspace
                        : () => onOpenIdeas(firstWs.id),
                  ),
                  _StepChip(
                    number: '3',
                    label: l10n.t('home.pathShip'),
                    onTap: summary.quietProject != null
                        ? () => onOpenProject(summary.quietProject!.id)
                        : firstWs == null
                        ? onCreateWorkspace
                        : () => onOpenWorkspace(firstWs),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  ({String title, String body, String cta, VoidCallback action}) _recommend(
    Appearance l10n,
  ) {
    if (workspaces.isEmpty) {
      return (
        title: l10n.t('home.nextCreateWsTitle'),
        body: l10n.t('home.nextCreateWsBody'),
        cta: l10n.t('home.startWsCta'),
        action: onCreateWorkspace,
      );
    }
    if (summary.quietProject case final Project p) {
      return (
        title: l10n.t('home.nextQuietTitle', {'title': p.title}),
        body: l10n.t('home.nextQuietBody'),
        cta: l10n.t('home.openProject'),
        action: () => onOpenProject(p.id),
      );
    }
    if (summary.latestPrd case final prd?) {
      return (
        title: l10n.t('home.nextPrdTitle', {'title': prd.title}),
        body: l10n.t('home.nextPrdBody'),
        cta: l10n.t('project.openPrd'),
        action: () => onOpenPrd(prd.id),
      );
    }
    if (summary.latestOpenIdea case final idea?) {
      return (
        title: l10n.t('home.nextIdeaTitle', {'title': idea.title}),
        body: l10n.t('home.nextIdeaBody'),
        cta: l10n.t('home.openIdeas'),
        action: () => onOpenIdeas(idea.workspaceId),
      );
    }
    return (
      title: l10n.t('home.nextFirstIdeaTitle'),
      body: l10n.t('home.nextFirstIdeaBody'),
      cta: l10n.t('home.startIdeaCta'),
      action: onCapture,
    );
  }
}

class _StepChip extends StatelessWidget {
  const _StepChip({
    required this.number,
    required this.label,
    required this.onTap,
  });

  final String number;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Cobalt.space3,
          vertical: Cobalt.space2,
        ),
        decoration: BoxDecoration(
          color: palette.surfaceRaised,
          border: Border.all(
            color: palette.strokeSubtle,
            width: Cobalt.borderDivider,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              color: palette.brand,
              child: Text(
                number,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: palette.btnFg),
              ),
            ),
            const SizedBox(width: Cobalt.space2),
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.fgPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
