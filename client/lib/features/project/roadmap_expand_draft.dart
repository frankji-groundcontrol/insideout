part of 'roadmap_node_card.dart';

/// "Break down with AI". The AI only drafts: the server's expand route writes
/// nothing and answers `{children: [...]}`. A dialog says so while it waits,
/// which can take minutes. Then the person reads the draft, and only
/// confirming sends it to the confirm route, the one call that creates the
/// sub-tasks (rv4-FULL-01).
Future<void> _expandWithAI(
  BuildContext context,
  RoadmapNode node,
  Future<void> Function() onReload,
) async {
  final api = context.read<Session>().api;
  final l10n = context.read<Appearance>();
  final t = l10n.t;
  final draft = await showBlockModal<List<DraftSubtask>>(
    context: context,
    title: t('roadmap.expandAI'),
    // A stray click must not throw away a draft that is minutes in the making.
    barrierDismissible: false,
    body: _Drafting(draft: () => api.expandRoadmapNode(node.id, l10n.locale)),
  );
  if (draft == null || !context.mounted) return;

  final theme = Theme.of(context);
  final done = await showWriteDialog(
    context: context,
    title: t('roadmap.expandReview'),
    confirmLabel: t('roadmap.expandConfirm', {'n': draft.length}),
    write: () async {
      await api.confirmExpandRoadmapNode(node.id, draft);
      return true;
    },
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in draft)
          Padding(
            padding: const EdgeInsets.only(bottom: Cobalt.space3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.title, style: theme.textTheme.titleSmall),
                if (c.description.isNotEmpty)
                  Text(c.description, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
      ],
    ),
  );
  if (done && context.mounted) await onReload();
}

/// Waits for [draft] and closes the dialog with it; an empty or failed one
/// says so in place.
class _Drafting extends StatefulWidget {
  const _Drafting({required this.draft});

  final Future<List<DraftSubtask>> Function() draft;

  @override
  State<_Drafting> createState() => _DraftingState();
}

class _DraftingState extends State<_Drafting> {
  Object? _error;
  var _empty = false;

  @override
  void initState() {
    super.initState();
    _draft();
  }

  Future<void> _draft() async {
    try {
      final draft = await widget.draft();
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      if (draft.isNotEmpty) {
        closeModal(context, draft);
        return;
      }
      setState(() => _empty = true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    if (_empty) return Text(t('roadmap.expandEmpty'));
    final error = _error;
    if (error == null) return BlockLoading(label: t('roadmap.expandWaiting'));
    return BlockError(
      title: t('roadmap.expandFailed'),
      error: error,
      onRetry: () {
        setState(() => _error = null);
        _draft();
      },
    );
  }
}
