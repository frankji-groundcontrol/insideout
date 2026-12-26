import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../theme/field_card.dart';
import 'dashboard_data.dart';

/// Right-hand workspace directory: compact Create / Join controls under the
/// heading, where any number of workspaces leaves them in sight, then the cards.
class HomeWorkspaceColumn extends StatelessWidget {
  const HomeWorkspaceColumn({
    super.key,
    required this.workspaces,
    required this.summary,
    required this.onOpen,
    required this.onOpenIdeas,
    required this.onJoin,
    required this.onCreate,
  });

  final List<Workspace> workspaces;
  final DashboardSummary summary;
  final void Function(Workspace w) onOpen;
  final void Function(String workspaceId) onOpenIdeas;
  final VoidCallback onJoin;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    if (workspaces.isEmpty) {
      return BlockEmpty(
        icon: Icons.workspaces_outlined,
        title: l10n.t('workspace.title'),
        body: l10n.t('workspace.empty'),
        action: Wrap(
          spacing: Cobalt.space3,
          runSpacing: Cobalt.space3,
          alignment: WrapAlignment.center,
          children: [
            BlockButton(
              label: l10n.t('workspace.create'),
              icon: Icons.add,
              onPressed: onCreate,
            ),
            BlockButton(
              label: l10n.t('workspace.join'),
              variant: BlockButtonVariant.secondary,
              onPressed: onJoin,
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.t('workspace.title').toUpperCase(), style: eyebrow(context)),
        const SizedBox(height: Cobalt.space3),
        Row(
          children: [
            Expanded(
              child: BlockButton(
                label: l10n.t('workspace.createTitle'),
                icon: Icons.add,
                size: BlockButtonSize.sm,
                variant: BlockButtonVariant.secondary,
                expand: true,
                onPressed: onCreate,
              ),
            ),
            const SizedBox(width: Cobalt.space2),
            Expanded(
              child: BlockButton(
                label: l10n.t('workspace.joinTitle'),
                icon: Icons.group_add_outlined,
                size: BlockButtonSize.sm,
                variant: BlockButtonVariant.secondary,
                expand: true,
                onPressed: onJoin,
              ),
            ),
          ],
        ),
        const SizedBox(height: Cobalt.space3),
        for (var i = 0; i < workspaces.length; i++) ...[
          if (i > 0) const SizedBox(height: Cobalt.space3),
          _WorkspaceCard(
            workspace: workspaces[i],
            stats: summary.byWorkspace[workspaces[i].id],
            failed: summary.failed,
            onOpen: () => onOpen(workspaces[i]),
            onOpenIdeas: () => onOpenIdeas(workspaces[i].id),
          ),
        ],
      ],
    );
  }
}

class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard({
    required this.workspace,
    required this.stats,
    required this.failed,
    required this.onOpen,
    required this.onOpenIdeas,
  });

  final Workspace workspace;
  final WorkspaceStats? stats;
  final Set<HistoryKind> failed;
  final VoidCallback onOpen;
  final VoidCallback onOpenIdeas;

  /// The counts that could be read.
  String _countsLine(Appearance l10n, WorkspaceStats s) {
    final ideas = l10n.t(
      s.ideaCount == 1 ? 'home.ideaCountOne' : 'home.ideaCount',
      {'n': s.ideaCount},
    );
    final prds = l10n.t(
      s.prdCount == 1 ? 'home.prdCountOne' : 'home.prdCount',
      {'n': s.prdCount},
    );
    final projects = l10n.t(
      s.projectCount == 1 ? 'home.projectCountOne' : 'home.projectCount',
      {'n': s.projectCount},
    );
    return [
      if (!failed.contains(HistoryKind.idea)) ideas,
      if (!failed.contains(HistoryKind.prd)) prds,
      if (!failed.contains(HistoryKind.update)) projects,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final memberText = l10n.t(
      workspace.memberCount == 1 ? 'workspace.membersOne' : 'workspace.members',
      {'count': workspace.memberCount},
    );
    return FieldCard(
      onTap: onOpen,
      padding: const EdgeInsets.all(Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  workspace.title,
                  style: theme.textTheme.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.chevron_right, color: palette.fgMuted),
            ],
          ),
          const SizedBox(height: Cobalt.space1),
          Text(
            '${l10n.t('workspace.role.${workspace.roleKey}')} · $memberText',
            style: theme.textTheme.bodySmall,
          ),
          if (stats != null && failed.length < HistoryKind.values.length) ...[
            const SizedBox(height: Cobalt.space2),
            Text(
              _countsLine(l10n, stats!),
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.fgSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: Cobalt.space3),
          Row(
            children: [
              Expanded(
                child: BlockButton(
                  label: l10n.t('workspace.ideas'),
                  size: BlockButtonSize.sm,
                  variant: BlockButtonVariant.secondary,
                  expand: true,
                  onPressed: onOpenIdeas,
                ),
              ),
              const SizedBox(width: Cobalt.space2),
              Expanded(
                child: BlockButton(
                  label: l10n.t('home.openBoard'),
                  size: BlockButtonSize.sm,
                  variant: BlockButtonVariant.secondary,
                  expand: true,
                  onPressed: onOpen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
