import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_menu_item.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';

/// One member with their role and, in the menu, what the reader may do. A
/// manager manages everyone but the owner, who hands the workspace over
/// before leaving; anyone else only leaves (removes themselves).
class MemberCard extends StatelessWidget {
  const MemberCard({
    super.key,
    required this.member,
    required this.workspace,
    required this.self,
    required this.onAction,
  });

  final WorkspaceMember member;
  final Workspace workspace;

  /// Whether [member] is the reader.
  final bool self;

  /// Called with the new role, `owner` or `remove`.
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final admin = workspace.myRole == 'admin';
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return FieldCard(
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space4,
        vertical: Cobalt.space3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member.username, style: theme.textTheme.titleSmall),
                Text(
                  '${member.email} · ${l10n.t('workspace.role.${member.roleKey}')}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (!member.isOwner && (admin || self))
            PopupMenuButton<String>(
              tooltip: l10n.t('common.moreActions'),
              onSelected: onAction,
              itemBuilder: (_) => [
                if (admin) ...[
                  if (member.role == 'admin')
                    BlockMenuItem(
                      value: 'member',
                      child: Text(l10n.t('workspace.makeMember')),
                    )
                  else
                    BlockMenuItem(
                      value: 'admin',
                      child: Text(l10n.t('workspace.makeManager')),
                    ),
                  // Only the owner deletes, and only they hand over.
                  if (workspace.canDelete)
                    BlockMenuItem(
                      value: 'owner',
                      child: Text(l10n.t('workspace.handOver')),
                    ),
                ],
                BlockMenuItem(
                  value: 'remove',
                  child: Text(
                    l10n.t(self ? 'workspace.leave' : 'workspace.removeMember'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
