part of 'roadmap_node_card.dart';

/// Who can open the task, then delegate and hand back: the owner changes on the record (an assignment
/// row and a feed update), not through a silent edit.
extension _NodeDelegate on _NodeMenu {
  Future<void> _access(BuildContext context) async {
    final api = context.read<Session>().api;
    String? workspaceId;
    final read = await guardWrite(context, () async {
      workspaceId = (await api.getProject(projectId)).project.workspaceId;
    }, failedKey: 'myWork.openFailed');
    if (!read || !context.mounted) return;
    await showPageAccess(
      context,
      kind: PageKind.task,
      id: node.id,
      title: node.title,
      workspaceId: workspaceId!,
      hasParent: true,
    );
    if (context.mounted) await onReload();
  }

  Future<void> _delegate(BuildContext context, Appearance l10n) async {
    final api = context.read<Session>().api;
    final t = l10n.t;
    List<WorkspaceMember> members = const [];
    try {
      final project = await api.getProject(projectId);
      members = await api.listMembers(project.project.workspaceId);
    } on Exception {
      // An empty picker: the dialog says nothing can be chosen.
    }
    if (!context.mounted) return;
    String? to;
    final missing = ValueNotifier(false);
    final note = TextEditingController();
    final done = await showWriteDialog(
      context: context,
      title: t('roadmap.delegateTitle', {'title': node.title}),
      confirmLabel: t('roadmap.delegateConfirm'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Cobalt.space4,
        children: [
          ValueListenableBuilder(
            valueListenable: missing,
            builder: (ctx, none, _) => StatefulBuilder(
              builder: (ctx, setLocal) => BlockSelect<String?>(
                key: const Key('delegate-picker'),
                label: t('roadmap.delegatePick'),
                value: to,
                errorText: none ? t('common.fieldRequired') : null,
                options: [
                  for (final m in members)
                    if (m.userId != node.ownerId)
                      (value: m.userId, label: m.username),
                ],
                onChanged: (v) {
                  setLocal(() => to = v);
                  missing.value = false;
                },
              ),
            ),
          ),
          BlockField(
            key: const Key('delegate-note'),
            controller: note,
            label: t('roadmap.assignNote'),
            maxLength: 500,
          ),
        ],
      ),
      write: () async {
        final target = to;
        missing.value = target == null;
        if (target == null) return false;
        await api.delegateRoadmapNode(node.id, target, note: note.text.trim());
        return true;
      },
    );
    if (done && context.mounted) await onReload();
    // The note controller is left to GC: the pop animation still holds its
    // field.
  }

  Future<void> _handBack(BuildContext context, Appearance l10n) async {
    final t = l10n.t;
    final session = context.read<Session>();
    final api = session.api;
    // Whoever made the latest hand-over gets it back; the server decides.
    NodeAssignment? handed;
    try {
      handed = (await api.listNodeAssignments(
        node.id,
      )).where((a) => a.kind == 'delegate').firstOrNull;
    } on Exception {
      // Unnamed, the dialog names the task alone.
    }
    if (!context.mounted) return;
    final to = handed?.assignedBy == session.user?.id
        ? null
        : handed?.assignedByName;
    final values = await showBlockForm(
      context: context,
      title: t(to == null ? 'roadmap.handBackTitle' : 'roadmap.handBackTo', {
        'title': node.title,
        'name': to,
      }),
      confirmLabel: t('roadmap.handBack'),
      fields: [BlockFormField(label: t('roadmap.assignNote'), maxLength: 500)],
      onSubmit: (values) =>
          api.handBackRoadmapNode(node.id, note: values.first.trim()),
    );
    if (values != null && context.mounted) await onReload();
  }
}
