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
    required super.moves,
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
    required this.moves,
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
  final ({int? up, int? down}) moves;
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
    BlockMenuItem<String> item(String value, String key) =>
        BlockMenuItem(value: value, child: Text(l10n.t(key)));
    final mine =
        node.ownerId != null &&
        node.ownerId == context.read<Session>().user?.id;
    final bookmarks = context.watch<BookmarksController?>();
    final bookmarked = bookmarks?.contains(node.id) ?? false;
    final canBookmark =
        bookmarks != null && bookmarks.loaded && !bookmarks.isPending(node.id);
    final hasWindow =
        RoadmapWindowScope.maybeOf(context) != null && !openedRoot;
    return PopupMenuButton<String>(
      tooltip: context.watch<Appearance>().t('roadmap.menuOf', {
        'title': node.title,
      }),
      onSelected: (value) => _act(context, value),
      // Read items for everyone; write items only where the server's
      // authority rule (canWrite) says they would succeed. In groups: the task
      // itself, more tasks, its place, its outcome, its people, its end.
      itemBuilder: (_) => _grouped([
        [
          item('open', 'roadmap.openTree'),
          if (hasWindow) item('window', 'roadmap.openWindow'),
          if (canBookmark)
            item(
              bookmarked ? 'bookmark_remove' : 'bookmark_add',
              bookmarked ? 'roadmap.unbookmark' : 'roadmap.bookmark',
            ),
          item('details', 'roadmap.details'),
          if (node.canWrite) item('edit', 'roadmap.edit'),
        ],
        [
          if (node.canWrite) item('child', 'roadmap.addChild'),
          if (onAddAfter != null) item('after', 'roadmap.addAfter'),
          if (onAddParallel != null) item('parallel', 'roadmap.addParallel'),
          if (node.canWrite) item('expand', 'roadmap.expandAI'),
        ],
        [
          if (_restructure) ...[
            if (moves.up != null) item('up', 'roadmap.moveUp'),
            if (moves.down != null) item('down', 'roadmap.moveDown'),
          ],
          if (node.canWrite) ...[
            item('depends', 'roadmap.dependsOn'),
            item('prd', 'roadmap.prdLink'),
          ],
        ],
        [
          // The validation leg lives on leaves: observations name one
          // piece of shipped work, and only a done leaf has an outcome to
          // confirm — a plan writer's call.
          if (node.canWrite && descendants == 0) ...[
            item('observe', 'roadmap.observe'),
            if (node.status == 'done' && planWriter)
              item('validate', 'roadmap.validate'),
          ],
        ],
        [
          if (_restructure) item('delegate', 'roadmap.delegate'),
          if (mine) item('handback', 'roadmap.handBack'),
          if (node.access == 'manage') item('access', 'access.title'),
        ],
        [
          if (_restructure)
            BlockMenuItem(
              value: 'delete',
              child: Text(
                l10n.t('roadmap.delete'),
                style: TextStyle(color: Cobalt.of(context).fgDanger),
              ),
            )
          else if (node.canWrite)
            PopupMenuItem<String>(
              enabled: false,
              height: 36,
              child: Text(
                l10n.t('roadmap.requiresParentOwner'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ]),
    );
  }

  /// The groups that hold something, with a line between each two.
  static List<PopupMenuEntry<String>> _grouped(
    List<List<PopupMenuEntry<String>>> groups,
  ) {
    final shown = groups.where((g) => g.isNotEmpty);
    return [
      for (final (i, g) in shown.indexed) ...[
        if (i > 0) const PopupMenuDivider(),
        ...g,
      ],
    ];
  }

  Future<void> _act(BuildContext context, String value) async {
    final api = context.read<Session>().api;
    final l10n = context.read<Appearance>();
    if (value == 'after') {
      onAddAfter?.call();
    } else if (value == 'parallel') {
      onAddParallel?.call();
    } else if (value == 'open') {
      final scope = RoadmapWindowScope.maybeOf(context);
      if (scope != null && scope.embedded) {
        scope.drill(node.id);
      } else {
        GoRouter.maybeOf(
          context,
        )?.go('/projects/$projectId/roadmap/${node.id}');
      }
    } else if (value == 'window') {
      RoadmapWindowScope.maybeOf(context)?.open(node.id);
    } else if (value == 'bookmark_add' || value == 'bookmark_remove') {
      final bookmarks = context.read<BookmarksController?>();
      if (bookmarks != null) {
        final add = value == 'bookmark_add';
        await guardWrite(
          context,
          () => add ? bookmarks.add(node.id) : bookmarks.remove(node.id),
        );
      }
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
    } else if (value == 'up' || value == 'down') {
      final done = await guardWrite(
        context,
        () => api.moveRoadmapNode(
          node.id,
          parentId: node.parentId,
          position: (value == 'up' ? moves.up : moves.down)!,
        ),
        failedKey: 'roadmap.moveFailed',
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

extension _NodeEdit on _NodeMenu {
  Future<void> _edit(BuildContext context, Appearance l10n) async {
    final api = context.read<Session>().api;
    List<WorkspaceMember> members = const [];
    if (_restructure) {
      try {
        final project = await api.getProject(projectId);
        members = await api.listMembers(project.project.workspaceId);
      } on Exception {
        // Owner picker stays empty; the rest of the edit still works.
      }
    }
    if (!context.mounted) return;
    final form = GlobalKey<_NodeEditFormState>();
    final saved = await showWriteDialog(
      context: context,
      title: l10n.t('roadmap.edit'),
      confirmLabel: l10n.t('roadmap.save'),
      body: _NodeEditForm(
        key: form,
        node: node,
        // A delegate keeps the root they were handed: no owner picker.
        members: _restructure ? members : null,
        inheritedOwner: inheritedOwner,
      ),
      write: () async => await form.currentState?.save() ?? false,
    );
    if (saved && context.mounted) await onReload();
  }
}
