import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_modal.dart';
import '../../widgets/guarded_action.dart';

/// Asks before [member] goes, or before the reader leaves, and says what is
/// lost.
Future<bool> askRemoval(
  BuildContext context,
  Workspace ws,
  WorkspaceMember member, {
  required bool leaving,
}) {
  final t = context.read<Appearance>().t;
  final tasks = member.taskCount;
  return showBlockConfirm(
    context: context,
    title: leaving
        ? t('workspace.leaveTitle', {'name': ws.title})
        : t('workspace.removeTitle', {'name': member.username}),
    message: [
      leaving
          ? t('workspace.leaveConfirm')
          : t('workspace.removeConfirm', {'name': member.username}),
      if (tasks > 0)
        t(
          tasks == 1
              ? 'workspace.ownerlessTasksOne'
              : 'workspace.ownerlessTasks',
          {'n': tasks},
        ),
    ].join('\n\n'),
    confirmText: t(leaving ? 'workspace.leave' : 'workspace.removeMember'),
    danger: true,
  );
}

/// Asks before the workspace is deleted, naming it and counting what goes
/// with it; the counts are read first, and without them nothing is asked.
Future<bool> askDeletion(BuildContext context, Workspace ws) async {
  final t = context.read<Appearance>().t;
  final api = context.read<Session>().api;
  late final int projects, prds;
  final read = await guardWrite(context, () async {
    projects = (await api.listProjects(ws.id)).length;
    prds = (await api.listWorkspacePrds(ws.id)).length;
  }, failedKey: 'workspace.countFailed');
  if (!read || !context.mounted) return false;
  String count(int n, String one, String many) =>
      t(n == 1 ? one : many, {'n': n, 'count': n});
  return showBlockConfirm(
    context: context,
    title: t('workspace.deleteWorkspace'),
    message: t('workspace.deleteWorkspaceConfirm', {
      'name': ws.title,
      'members': count(
        ws.memberCount,
        'workspace.membersOne',
        'workspace.members',
      ),
      'projects': count(projects, 'home.projectCountOne', 'home.projectCount'),
      'prds': count(prds, 'home.prdCountOne', 'home.prdCount'),
    }),
    confirmText: t('common.delete'),
    danger: true,
  );
}
