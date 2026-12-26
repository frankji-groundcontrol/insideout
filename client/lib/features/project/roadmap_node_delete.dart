part of 'roadmap_node_card.dart';

extension _NodeDelete on _NodeMenu {
  /// Delete the node and its branch. The question names what goes with it: for
  /// a task without sub-tasks all of it, evidence too. A branch with history
  /// answers 409 roadmap_delete_has_history with what it would lose; that is
  /// asked again, and force goes only after the person agrees.
  Future<void> _delete(BuildContext context, Appearance l10n) async {
    final api = context.read<Session>().api;
    final t = l10n.t;
    // Null where it is not known: the server then says what there is.
    int? evidence;
    if (descendants == 0) {
      try {
        evidence = (await api.listNodeEvidence(node.id)).length;
      } on Exception {
        // Asked about without it.
      }
      if (!context.mounted) return;
    }
    final ok = await showBlockConfirm(
      context: context,
      title: t('roadmap.delete'),
      message: t(
        switch ((descendants, evidence ?? 0)) {
          (0, 0) => 'roadmap.deleteConfirm',
          (0, _) => 'roadmap.deleteConfirmWith',
          (1, _) => 'roadmap.deleteConfirmOne',
          _ => 'roadmap.deleteConfirmMany',
        },
        {
          'title': node.title,
          'n': descendants,
          'what': _evidenceCount(t, evidence ?? 0),
        },
      ),
      confirmText: t('common.delete'),
      danger: true,
    );
    if (!ok || !context.mounted) return;
    // It was asked about with all it has, so the server need not ask again.
    final known =
        evidence != null &&
        (evidence > 0 || node.status == 'done' || node.status == 'validated');
    var deleted = false;
    final done = await guardWrite(context, () async {
      try {
        await api.deleteRoadmapNode(node.id, force: known);
      } on ApiException catch (e) {
        if (e.code != 'roadmap_delete_has_history' || !context.mounted) {
          rethrow;
        }
        if (!await _confirmLoss(context, t, e) || !context.mounted) return;
        await api.deleteRoadmapNode(node.id, force: true);
      }
      deleted = true;
    }, failedKey: 'write.notDeleted');
    if (!done || !deleted || !context.mounted) return;
    if (onDeleted != null) {
      onDeleted!();
    } else if (openedRoot) {
      // This route's node is gone: open the parent's tree, or the whole one.
      final parent = node.parentId == null ? '' : '/${node.parentId}';
      GoRouter.maybeOf(context)?.go('/projects/$projectId/roadmap$parent');
    } else {
      await onReload();
    }
  }

  static String _evidenceCount(TFn t, int n) =>
      t(n == 1 ? 'prd.evidenceCountOne' : 'prd.evidenceCount', {'n': n});

  /// Names what a branch with history takes along, leaving out what it has not.
  Future<bool> _confirmLoss(BuildContext context, TFn t, ApiException e) {
    final finished = (e.doneCount ?? 0) + (e.validatedCount ?? 0);
    final evidence = e.evidenceCount ?? 0;
    final parts = [
      if (finished > 0)
        t(
          finished == 1 ? 'roadmap.finishedCountOne' : 'roadmap.finishedCount',
          {'n': finished},
        ),
      if (evidence > 0) _evidenceCount(t, evidence),
    ];
    return showBlockConfirm(
      context: context,
      title: t('roadmap.deleteHistoryTitle'),
      message: t('roadmap.deleteHistoryConfirm', {
        'title': node.title,
        'what': parts.length < 2
            ? parts.join()
            : t('roadmap.listAnd', {'rest': parts.first, 'last': parts.last}),
      }),
      confirmText: t('roadmap.deleteHistoryAction'),
      danger: true,
    );
  }
}
