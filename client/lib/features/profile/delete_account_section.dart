import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../auth/password_dialog.dart';

/// The profile page's danger block: deletes the signed-in account after the
/// current password, clears the session and returns to the landing page
/// (FE-07; the route is in docs/usage/account-deletion.md).
class DeleteAccountSection extends StatelessWidget {
  const DeleteAccountSection({super.key});

  Future<void> _delete(BuildContext context) async {
    final t = context.read<Appearance>().t;
    final session = context.read<Session>();
    final deleted = await askPassword(
      context: context,
      title: t('profile.deleteAccount'),
      body: _WhatGoes(session.api.listWorkspaces()),
      label: t('profile.currentPassword'),
      confirmLabel: t('profile.deleteForever'),
      danger: true,
      onSubmit: session.api.deleteMe,
      errorText: (e) => e is ApiException && e.status == 403
          ? t('profile.deleteWrongPassword')
          : localizedError(e, t),
    );
    if (deleted != true) return;
    await session.clear();
    if (context.mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return Padding(
      padding: const EdgeInsets.only(top: Cobalt.space8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.t('profile.dangerTitle').toUpperCase(),
            style: eyebrow(context),
          ),
          const SizedBox(height: Cobalt.space2),
          Text(
            '${l10n.t('profile.deleteHint')} ${l10n.t('profile.deleteAlone')}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: Cobalt.space3),
          BlockButton(
            label: l10n.t('profile.deleteAccount'),
            icon: Icons.delete_forever_outlined,
            variant: BlockButtonVariant.danger,
            onPressed: () => _delete(context),
          ),
        ],
      ),
    );
  }
}

/// Names the workspaces that go with the account, once they are known.
class _WhatGoes extends StatelessWidget {
  const _WhatGoes(this.workspaces);

  final Future<List<Workspace>> workspaces;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return FutureBuilder(
      future: workspaces,
      builder: (context, read) {
        final mine = [
          for (final w in read.data ?? const <Workspace>[])
            if (w.memberCount == 1) w.title,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('profile.deleteConfirm')),
            const SizedBox(height: Cobalt.space2),
            Text(t('profile.deleteAlone')),
            if (mine.isNotEmpty) ...[
              const SizedBox(height: Cobalt.space2),
              Text(
                t('profile.deleteNamed', {'names': mine.join(', ')}),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ],
        );
      },
    );
  }
}
