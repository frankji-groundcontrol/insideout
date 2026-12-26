import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/loop_focus.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import '../../widgets/write_dialog.dart';
import 'prd_writes.dart';
import 'unsaved_edits.dart';

/// Moving and deleting the PRD on the page.
mixin PrdLife<T extends StatefulWidget> on PrdWrites<T> {
  /// Who may write its roadmap has changed with the project.
  void onMoved(Prd moved);

  Future<void> movePrd() async {
    final moved = await askPrdMove(context, prd!);
    if (moved == null || !mounted) return;
    showPrd(moved);
    onMoved(moved);
  }

  Future<void> removePrd() async {
    final workspaceId = prd!.workspaceId;
    if (!await deletePrd(context, prd!) || !mounted) return;
    unwatchEdits(editors.holdsEdits); // nothing is left to save
    context.go('/workspace/$workspaceId'); // it was listed there
  }
}

/// Asks before [prd] is deleted, naming it and what the server counts with it,
/// then deletes it. True once it is gone; the dock no longer leads to it.
Future<bool> deletePrd(BuildContext context, Prd prd) async {
  final t = context.read<Appearance>().t;
  final api = context.read<Session>().api;
  final focus = context.read<LoopFocus>();
  late final PrdContents all;
  final read = await guardWrite(
    context,
    () async => all = await api.prdContents(prd.id),
    failedKey: 'prd.countFailed',
  );
  if (!read || !context.mounted) return false;
  final things = [
    for (final (n, one, many) in [
      (all.chats, 'prd.deleteChatsOne', 'prd.deleteChats'),
      (all.revisions, 'prd.deleteRevisionsOne', 'prd.deleteRevisions'),
      (all.commits, 'prd.deleteCommitsOne', 'prd.deleteCommits'),
      (all.tasks, 'prd.deleteTasksOne', 'prd.deleteTasks'),
    ])
      if (n > 0) '• ${t(n == 1 ? one : many, {'n': n})}',
  ].join('\n');
  final sure = await showBlockConfirm(
    context: context,
    title: t('prd.deleteTitle', {'name': prd.title}),
    message: things.isEmpty
        ? t('prd.deleteBodyBare')
        : t('prd.deleteBody', {'things': things}),
    confirmText: t('common.delete'),
    danger: true,
  );
  if (!sure || !context.mounted) return false;
  final gone = await guardWrite(
    context,
    () => api.deletePrd(prd.id),
    failedKey: 'write.notDeleted',
  );
  if (gone) focus.forgetPrd(prd.id);
  return gone;
}

/// Asks where [prd] goes, among the projects the reader may add to, and moves
/// it. The moved PRD, or null when it stays.
Future<Prd?> askPrdMove(BuildContext context, Prd prd) async {
  final t = context.read<Appearance>().t;
  final api = context.read<Session>().api;
  final messenger = ScaffoldMessenger.of(context);
  final focus = context.read<LoopFocus>();
  var projects = const <Project>[];
  final read = await guardWrite(
    context,
    () async => projects = await api.listProjects(prd.workspaceId),
    failedKey: 'myWork.openFailed',
  );
  if (!read || !context.mounted) return null;
  var to = prd.projectId ?? '';
  Prd? moved;
  await showWriteDialog(
    context: context,
    title: t('prd.moveTo'),
    confirmLabel: t('prd.move'),
    write: () async {
      moved = await api.movePrd(prd.id, to.isEmpty ? null : to);
      return true;
    },
    body: StatefulBuilder(
      builder: (_, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Cobalt.space4,
        children: [
          Text(
            t(
              projects.any((p) => p.canWritePlan && p.id != prd.projectId)
                  ? 'prd.moveHint'
                  : 'prd.moveNowhere',
            ),
          ),
          BlockSelect<String>(
            label: t('prd.moveProject'),
            value: to,
            options: [
              (value: '', label: t('prd.moveNone')),
              for (final p in projects)
                if (p.canWritePlan || p.id == prd.projectId)
                  (value: p.id, label: p.title),
            ],
            onChanged: (v) => setLocal(() => to = v ?? to),
          ),
        ],
      ),
    ),
  );
  if (moved?.projectId case final id?) {
    focus.rememberProject(id, workspaceId: prd.workspaceId);
  }
  // It came out of a project not everyone can open, and stays that closed.
  if (moved != null && moved!.restricted && !prd.restricted) {
    messenger.showSnackBar(SnackBar(content: Text(t('prd.moveHidden'))));
  }
  return moved;
}
