import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../theme/field_card.dart';

/// Shared invite-code card used on both the Workspace board and Settings,
/// with a SnackBar confirmation when copied. Only managers get the code; a
/// member reads whom to ask for it.
class WorkspaceInviteCard extends StatelessWidget {
  const WorkspaceInviteCard({
    super.key,
    required this.workspace,
    required this.members,
    this.showAccountHint = true,
    this.onNewCode,
  });

  final Workspace workspace;
  final List<WorkspaceMember> members;
  final bool showAccountHint;

  /// Replaces the code, for whoever may.
  final VoidCallback? onNewCode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    if (!workspace.canEdit) {
      final managers = [
        for (final m in members)
          if (m.isOwner) m.username,
        for (final m in members)
          if (m.role == 'admin' && !m.isOwner) m.username,
      ];
      if (managers.isEmpty) return const SizedBox.shrink();
      return FieldCard(
        padding: const EdgeInsets.all(Cobalt.space4),
        child: Text(
          l10n.t('workspace.askCode', {'names': managers.take(3).join(', ')}),
          style: theme.textTheme.bodyMedium,
        ),
      );
    }
    return FieldCard(
      padding: const EdgeInsets.all(Cobalt.space4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('workspace.inviteHint').toUpperCase(),
                  style: eyebrow(context),
                ),
                const SizedBox(height: Cobalt.space1),
                SelectionArea(
                  child: Text(
                    l10n.t('workspace.inviteCode', {'code': workspace.code}),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (showAccountHint) ...[
                  const SizedBox(height: Cobalt.space2),
                  Text(
                    l10n.t('workspace.inviteAccountHint'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (onNewCode != null) ...[
                  const SizedBox(height: Cobalt.space2),
                  BlockButton(
                    label: l10n.t('workspace.newCode'),
                    icon: Icons.refresh,
                    size: BlockButtonSize.sm,
                    variant: BlockButtonVariant.secondary,
                    onPressed: onNewCode,
                  ),
                ],
              ],
            ),
          ),
          BlockIconButton(
            icon: Icons.copy,
            tooltip: l10n.t('common.copy'),
            onPressed: () async {
              var message = 'workspace.codeCopied';
              try {
                await Clipboard.setData(ClipboardData(text: workspace.code));
              } catch (_) {
                message = 'common.copyFailed';
              }
              if (!context.mounted) return;
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(l10n.t(message))));
            },
          ),
        ],
      ),
    );
  }
}
