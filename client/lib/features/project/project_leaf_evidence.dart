import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import 'roadmap_evidence_line.dart';
import 'roadmap_node_detail.dart';

const _kinds = {
  'activity',
  'implementation',
  'review',
  'release',
  'validation',
};

/// An evidence kind in the reader's language (FE-10); one the table does not
/// know stays as the server sent it.
String _kind(TFn t, String kind) =>
    _kinds.contains(kind) ? t('evidence.kind.$kind') : kind;

/// A top-level task may itself be a leaf, while a nested task may be a parent.
List<RoadmapNode> finishedLeaves(List<RoadmapNode> nodes) {
  final parents = {for (final node in nodes) node.parentId};
  return [
    for (final n in nodes)
      if (!parents.contains(n.id) &&
          (n.status == 'done' || n.status == 'validated'))
        n,
  ];
}

/// Fetch at most five leaves per click. Each leaf costs a separate request.
class ProjectLeafEvidence extends StatefulWidget {
  const ProjectLeafEvidence({super.key, required this.projectId});

  final String projectId;

  @override
  State<ProjectLeafEvidence> createState() => _ProjectLeafEvidenceState();
}

class _ProjectLeafEvidenceState extends State<ProjectLeafEvidence>
    with AutomaticKeepAliveClientMixin {
  List<RoadmapNode>? _finished;
  final _loaded = <({RoadmapNode node, List<NodeEvidence> rows})>[];
  Object? _error;
  bool _busy = false;

  // Returning from the updates feed should keep previously loaded batches.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _next();
  }

  Future<void> _next() async {
    if (_busy) return;
    final api = context.read<Session>().api;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final all = _finished ??= finishedLeaves(
        await api.listRoadmap(widget.projectId),
      );
      if (!mounted) return;
      final batch = await Future.wait(
        all.skip(_loaded.length).take(5).map((node) async {
          final rows = await api.listNodeEvidence(node.id);
          return (node: node, rows: rows);
        }),
      );
      if (!mounted) return;
      _loaded.addAll(batch);
    } on Exception catch (error) {
      // Retry starts at the same leaf, without losing the previous pages.
      _error = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loaded.isEmpty && _error == null) return const SizedBox.shrink();
    final t = context.watch<Appearance>().t;
    final more = (_finished?.length ?? 0) - _loaded.length;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Cobalt.space4,
        children: [
          Semantics(
            header: true,
            container: true,
            child: Text(
              t('evidence.doneTitle'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (_loaded.isNotEmpty) LayoutBuilder(builder: _cards),
          if (_error != null)
            BlockError(error: _error, onRetry: _next)
          else if (more > 0)
            Semantics(
              container: true,
              child: IntrinsicWidth(
                child: BlockButton(
                  label: t('evidence.more', {'n': more}),
                  variant: BlockButtonVariant.secondary,
                  size: BlockButtonSize.sm,
                  expand: true,
                  busy: _busy,
                  onPressed: _next,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cards(BuildContext context, BoxConstraints box) {
    const gap = Cobalt.space4;
    final wide = _loaded.length > 1 && box.maxWidth >= Cobalt.bpNarrow;
    final width = wide ? (box.maxWidth - gap) / 2 : box.maxWidth;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final leaf in _loaded)
          Semantics(
            container: true,
            child: SizedBox(
              width: width,
              child: LeafEvidenceCard(node: leaf.node, rows: leaf.rows),
            ),
          ),
      ],
    );
  }
}

class LeafEvidenceCard extends StatelessWidget {
  const LeafEvidenceCard({super.key, required this.node, required this.rows});

  final RoadmapNode node;
  final List<NodeEvidence> rows;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    return FieldCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Cobalt.space1,
        children: [
          Text(node.title, style: theme.textTheme.titleMedium),
          if (rows.isEmpty)
            Text(
              roadmapDoneBecause(t, node) ?? t('evidence.noRows'),
              style: theme.textTheme.bodySmall,
            ),
          for (final row in rows)
            RoadmapEvidenceLine(
              row,
              text: '${_kind(t, row.kind)}: ${row.detail}',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}
