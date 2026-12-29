part of 'roadmap_node_card.dart';

extension _NodeDelete on _NodeMenu {
  /// Delete the node and its branch, after one question that names what goes
  /// with it. The server counts that: the page does not hold the evidence.
  Future<void> _delete(BuildContext context, Appearance l10n) async {
    final api = context.read<Session>().api;
    final RoadmapBranch? initial = await (() async {
      try {
        return await api.roadmapBranch(node.id);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(localizedError(e, l10n.t))),
          );
        }
        return null;
      }
    })();
    if (initial == null || !context.mounted) return;
    var branch = initial;
    var deleted = false;
    final done = await guardWrite(context, () async {
      while (context.mounted && await _confirmDelete(context, l10n.t, branch)) {
        try {
          await api.deleteRoadmapNode(
            node.id,
            force: branch.finished + branch.evidence > 0,
          );
          deleted = true;
          return;
        } on ApiException catch (e) {
          // Recorded while the question stood: it is asked with that in it.
          if (e.code != 'roadmap_delete_has_history') rethrow;
          branch = branchCounts(
            live: e.liveCount,
            evidence: e.evidenceCount,
            done: e.doneCount,
            validated: e.validatedCount,
          );
        }
      }
    }, failedKey: 'write.notDeleted');
    if (!done || !deleted || !context.mounted) return;
    context.read<BookmarksController?>()?.refresh();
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

  Future<bool> _confirmDelete(BuildContext context, TFn t, RoadmapBranch b) {
    final evidence = t(
      b.evidence == 1 ? 'prd.evidenceCountOne' : 'prd.evidenceCount',
      {'n': b.evidence},
    );
    final parts = [
      if (b.finished > 0)
        t(
          b.finished == 1
              ? 'roadmap.finishedCountOne'
              : 'roadmap.finishedCount',
          {'n': b.finished},
        ),
      if (b.evidence > 0) evidence,
    ];
    final what = parts.length < 2
        ? parts.join()
        : t('roadmap.listAnd', {'rest': parts.first, 'last': parts.last});
    // A lone task is named itself, so only its evidence is news.
    final (key, named) = switch (b.subtasks) {
      0 when b.evidence == 0 => ('roadmap.deleteConfirm', ''),
      0 => ('roadmap.deleteConfirmWith', evidence),
      1 when what.isEmpty => ('roadmap.deleteConfirmOne', ''),
      1 => ('roadmap.deleteConfirmOneWith', what),
      _ when what.isEmpty => ('roadmap.deleteConfirmMany', ''),
      _ => ('roadmap.deleteConfirmManyWith', what),
    };
    return showBlockConfirm(
      context: context,
      title: t('roadmap.delete'),
      message: t(key, {'title': node.title, 'n': b.subtasks, 'what': named}),
      confirmText: t('common.delete'),
      danger: true,
    );
  }
}
