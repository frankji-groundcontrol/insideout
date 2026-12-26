part of 'roadmap_node_card.dart';

/// The node menu on its own, for the Canvas graph's node boxes.
class RoadmapNodeMenu extends _NodeMenu {
  const RoadmapNodeMenu({
    super.key,
    required super.projectId,
    required super.node,
    required super.onReload,
    required super.descendants,
    required super.planWriter,
    required super.parentWritable,
    required super.inheritedOwner,
    required super.openedRoot,
    super.onAddAfter,
    super.onAddParallel,
    super.onDeleted,
  });

  /// The menu's Edit, for a page that shows it as a button.
  Future<void> edit(BuildContext context) =>
      _edit(context, context.read<Appearance>());
}

class _NodeMenu extends StatelessWidget {
  const _NodeMenu({
    super.key,
    required this.projectId,
    required this.node,
    required this.onReload,
    required this.descendants,
    required this.planWriter,
    required this.parentWritable,
    required this.inheritedOwner,
    required this.openedRoot,
    this.onAddAfter,
    this.onAddParallel,
    this.onDeleted,
  });

  final String projectId;
  final RoadmapNode node;
  final Future<void> Function() onReload;
  final int descendants;
  final bool planWriter;
  final bool parentWritable;
  final ({String name, String via})? inheritedOwner;
  final bool openedRoot;

  /// On the Canvas, where the caller may add to the step's layer: a step
  /// that waits on this one, and one beside it.
  final VoidCallback? onAddAfter;
  final VoidCallback? onAddParallel;

  /// In the node's own window, which then closes instead of leaving the page.
  final VoidCallback? onDeleted;

  /// Move, delete and change the owner: a plan writer, or the owner of a
  /// branch above this node — a delegate keeps the root they were handed.
  bool get _restructure => node.canWrite && (planWriter || parentWritable);

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    PopupMenuItem<String> item(String value, String key) =>
        PopupMenuItem(value: value, child: Text(l10n.t(key)));
    return PopupMenuButton<String>(
      onSelected: (value) => _act(context, value),
      // Read items for everyone; write items only where the server's
      // authority rule (canWrite) says they would succeed.
      itemBuilder: (_) => [
        item('open', 'roadmap.openTree'),
        item('details', 'roadmap.details'),
        if (onAddAfter != null) item('after', 'roadmap.addAfter'),
        if (onAddParallel != null) item('parallel', 'roadmap.addParallel'),
        if (node.canWrite) ...[
          item('edit', 'roadmap.edit'),
          item('child', 'roadmap.addChild'),
          if (_restructure) ...[
            item('up', 'roadmap.moveUp'),
            item('down', 'roadmap.moveDown'),
          ],
          item('expand', 'roadmap.expandAI'),
          item('depends', 'roadmap.dependsOn'),
          item('prd', 'roadmap.prdLink'),
          // The validation leg lives on leaves: observations name one
          // piece of shipped work, and only a done leaf has an outcome to
          // confirm — a plan writer's call.
          if (descendants == 0) ...[
            item('observe', 'roadmap.observe'),
            if (node.status == 'done' && planWriter)
              item('validate', 'roadmap.validate'),
          ],
          if (_restructure) item('delegate', 'roadmap.delegate'),
        ],
        if (node.access == 'manage') item('access', 'access.title'),
        if (node.ownerId != null &&
            node.ownerId == context.read<Session>().user?.id)
          item('handback', 'roadmap.handBack'),
        if (_restructure) item('delete', 'roadmap.delete'),
      ],
    );
  }

  Future<void> _act(BuildContext context, String value) async {
    final api = context.read<Session>().api;
    final l10n = context.read<Appearance>();
    if (value == 'after') {
      onAddAfter?.call();
    } else if (value == 'parallel') {
      onAddParallel?.call();
    } else if (value == 'open') {
      GoRouter.maybeOf(context)?.go('/projects/$projectId/roadmap/${node.id}');
    } else if (value == 'details') {
      await showRoadmapNodeDetail(
        context,
        node,
        inheritedOwner: inheritedOwner,
        onReload: onReload,
        onEdit: node.canWrite ? () => _edit(context, l10n) : null,
      );
    } else if (value == 'access') {
      await _access(context);
    } else if (value == 'delegate') {
      await _delegate(context, l10n);
    } else if (value == 'handback') {
      await _handBack(context, l10n);
    } else if (value == 'edit') {
      await _edit(context, l10n);
    } else if (value == 'child') {
      final t = l10n.t;
      final values = await showBlockForm(
        context: context,
        title: t('roadmap.addChild'),
        confirmLabel: t('roadmap.add'),
        fields: [
          BlockFormField(
            label: t('roadmap.titleLabel'),
            required: true,
            maxLength: 200,
          ),
        ],
        onSubmit: (values) => api.createRoadmapNode(
          projectId,
          values.first.trim(),
          parentId: node.id,
        ),
      );
      if (values != null && context.mounted) await onReload();
    } else if (value == 'up') {
      final done = await guardWrite(
        context,
        () => api.moveRoadmapNode(
          node.id,
          parentId: node.parentId,
          position: node.position == 0 ? 0 : node.position - 1,
        ),
      );
      if (done && context.mounted) await onReload();
    } else if (value == 'down') {
      final done = await guardWrite(
        context,
        () => api.moveRoadmapNode(
          node.id,
          parentId: node.parentId,
          position: node.position + 1,
        ),
      );
      if (done && context.mounted) await onReload();
    } else if (value == 'depends') {
      await editRoadmapDependencies(
        context,
        projectId: projectId,
        node: node,
        onReload: onReload,
      );
    } else if (value == 'prd') {
      await editPrdLink(context, node: node, onReload: onReload);
    } else if (value == 'expand') {
      await _expandWithAI(context, node, onReload);
    } else if (value == 'observe') {
      await _observe(context, l10n);
    } else if (value == 'validate') {
      await _validate(context, l10n);
    } else if (value == 'delete') {
      await _delete(context, l10n);
    }
  }

  /// Delete the node and its branch. A branch with history answers 409
  /// roadmap_delete_has_history with what it would lose; that is shown in
  /// the build flow's words, and force goes only after the person agrees.
  Future<void> _delete(BuildContext context, Appearance l10n) async {
    final api = context.read<Session>().api;
    final t = l10n.t;
    final ok = await showBlockConfirm(
      context: context,
      title: t('roadmap.delete'),
      message: t(
        switch (descendants) {
          0 => 'roadmap.deleteConfirm',
          1 => 'roadmap.deleteConfirmOne',
          _ => 'roadmap.deleteConfirmMany',
        },
        {'title': node.title, 'n': descendants},
      ),
      confirmText: t('common.delete'),
      danger: true,
    );
    if (!ok || !context.mounted) return;
    var deleted = false;
    final done = await guardWrite(context, () async {
      try {
        await api.deleteRoadmapNode(node.id);
      } on ApiException catch (e) {
        if (e.code != 'roadmap_delete_has_history' || !context.mounted) {
          rethrow;
        }
        String count(String many, String one, int n) =>
            t(n == 1 ? one : many, {'n': n});
        final lose = await showBlockConfirm(
          context: context,
          title: t('roadmap.deleteHistoryTitle'),
          message: t('roadmap.deleteHistoryConfirm', {
            'nodes': count(
              'prd.nodeCount',
              'prd.nodeCountOne',
              e.liveCount ?? descendants + 1,
            ),
            'evidence': count(
              'prd.evidenceCount',
              'prd.evidenceCountOne',
              e.evidenceCount ?? 0,
            ),
            'done': e.doneCount ?? 0,
            'validated': e.validatedCount ?? 0,
          }),
          confirmText: t('roadmap.deleteHistoryAction'),
          danger: true,
        );
        if (!lose || !context.mounted) return;
        await api.deleteRoadmapNode(node.id, force: true);
      }
      deleted = true;
    });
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

  /// The human confirm into validated: the reason is the form's one
  /// required field — a confirm that says nothing is refused.
  Future<void> _validate(BuildContext context, Appearance l10n) async {
    final api = context.read<Session>().api;
    final t = l10n.t;
    final values = await showBlockForm(
      context: context,
      title: t('roadmap.validate'),
      confirmLabel: t('common.confirm'),
      fields: [
        BlockFormField(
          label: t('roadmap.validateHint'),
          multiline: true,
          required: true,
          maxLength: 2000,
        ),
      ],
      onSubmit: (values) =>
          api.validateRoadmapNode(node.id, values.first.trim()),
    );
    if (values != null && context.mounted) await onReload();
  }
}
