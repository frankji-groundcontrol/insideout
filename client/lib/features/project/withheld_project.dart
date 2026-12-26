import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../access/ask_access.dart';

/// A member may still open shared tasks while waiting for project access.
class WithheldProject extends StatelessWidget {
  const WithheldProject({super.key, required this.projectId});

  final String projectId;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return BlockEmpty(
      icon: Icons.lock_outline,
      title: t('access.withheldTitle'),
      body: t('access.withheldBody'),
      action: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Cobalt.space3,
        runSpacing: Cobalt.space3,
        children: [
          BlockButton(
            label: t('roadmap.title'),
            icon: Icons.account_tree_outlined,
            onPressed: () => context.go('/projects/$projectId/roadmap'),
          ),
          AskAccessButton(kind: PageKind.project, id: projectId),
        ],
      ),
    );
  }
}
