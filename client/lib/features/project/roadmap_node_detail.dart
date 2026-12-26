import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_modal.dart';
import '../../theme/block_modal_close.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../alerts/urgent_ask.dart';
import '../deadlines/deadline_answer.dart';
import 'roadmap_evidence_line.dart';
import 'roadmap_prd_link.dart';

/// The node detail: what the node is, the PRD text it comes from, who holds
/// it, how far its leaves are, its evidence and who handed it to whom. Its
/// writes are marking a changed PRD text as checked and answering its date.
/// [onFocus] adds a button that opens the node as its own tree, [onEdit] one
/// that opens its edit form.
Future<void> showRoadmapNodeDetail(
  BuildContext context,
  RoadmapNode node, {
  ({String name, String via})? inheritedOwner,
  Future<void> Function()? onReload,
  VoidCallback? onFocus,
  VoidCallback? onEdit,
}) => showBlockModal<void>(
  context: context,
  title: node.title,
  body: RoadmapNodeDetailBody(
    node: node,
    inheritedOwner: inheritedOwner,
    onReload: onReload,
  ),
  footer: onFocus == null && onEdit == null
      ? null
      : [
          if (onFocus != null)
            _LeaveFor(
              label: context.read<Appearance>().t('myWork.focus'),
              icon: Icons.account_tree_outlined,
              then: onFocus,
            ),
          if (onEdit != null)
            _LeaveFor(
              label: context.read<Appearance>().t('roadmap.edit'),
              icon: Icons.edit_outlined,
              then: onEdit,
            ),
        ],
);

/// Closes the details, then goes on to what the button names.
class _LeaveFor extends StatelessWidget {
  const _LeaveFor({
    required this.label,
    required this.icon,
    required this.then,
  });

  final String label;
  final IconData icon;
  final VoidCallback then;

  @override
  Widget build(BuildContext context) => BlockButton(
    label: label,
    icon: icon,
    onPressed: () {
      if (closeModal<void>(context)) then();
    },
  );
}

/// Who holds [node]: its own owner, else the one it inherits and the
/// ancestor it comes through; null when nobody does.
String? roadmapOwnerLabel(
  String Function(String key, [Map<String, Object?>? args]) t,
  RoadmapNode node,
  ({String name, String via})? inherited,
) {
  if (node.ownerName.isNotEmpty) return node.ownerName;
  if (inherited == null) return null;
  return t('roadmap.ownerVia', {
    'name': inherited.name.isEmpty ? t('roadmap.someone') : inherited.name,
    'via': inherited.via,
  });
}

/// The words that marked [node] done without evidence, where the evidence
/// would be; null when there are none.
String? roadmapDoneBecause(
  String Function(String key, [Map<String, Object?>? args]) t,
  RoadmapNode node,
) =>
    node.completionReason.isEmpty ||
        (node.status != 'done' && node.status != 'validated')
    ? null
    : '${t('roadmap.completionReason')}: ${node.completionReason}';

/// The detail's content, which the detail modal shows.
class RoadmapNodeDetailBody extends StatefulWidget {
  const RoadmapNodeDetailBody({
    super.key,
    required this.node,
    this.inheritedOwner,
    this.onReload,
  });

  final RoadmapNode node;
  final ({String name, String via})? inheritedOwner;
  final Future<void> Function()? onReload;

  @override
  State<RoadmapNodeDetailBody> createState() => _RoadmapNodeDetailBodyState();
}

class _RoadmapNodeDetailBodyState extends State<RoadmapNodeDetailBody> {
  late Future<List<NodeEvidence>> _evidence;
  late Future<List<NodeAssignment>> _history;

  /// Who is in charge although nobody owns the task or a branch above it.
  Future<String>? _inCharge;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RoadmapNodeDetailBody old) {
    super.didUpdateWidget(old);
    // Read again after a write: a new owner or status adds to both lists.
    if (!identical(old.node, widget.node)) _load();
  }

  void _load() {
    final api = context.read<Session>().api;
    _evidence = api.listNodeEvidence(widget.node.id);
    _history = api.listNodeAssignments(widget.node.id);
    _inCharge = widget.node.ownerId == null && widget.inheritedOwner == null
        ? api
              .roadmapGlance(widget.node.id)
              .then((g) => g.inCharge?.name ?? '', onError: (_) => '')
        : null;
  }

  void _retry() => setState(_load);

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    Widget heading(String key) => Padding(
      padding: const EdgeInsets.only(top: Cobalt.space4, bottom: 4),
      child: Text(
        t(key),
        // labelLarge carries the button text colour, white on a light page.
        style: theme.textTheme.labelLarge?.copyWith(
          color: Cobalt.of(context).fgPrimary,
        ),
      ),
    );
    Widget line(String text) => Text(text, style: theme.textTheme.bodyMedium);
    final rollup = node.rollup;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line(t('roadmap.status.${node.status}')),
        if (node.description.isNotEmpty) ...[
          heading('roadmap.description'),
          line(node.description),
        ],
        if (node.acceptance.isNotEmpty) ...[
          heading('roadmap.acceptance'),
          line(node.acceptance),
        ],
        if (node.prd case final link?) ...[
          heading('roadmap.prdFrom'),
          PrdLinkDetail(node: node, link: link, onReload: widget.onReload),
        ],
        heading('roadmap.owner'),
        FutureBuilder(
          future: _inCharge,
          builder: (context, snap) => line(
            roadmapOwnerLabel(t, node, widget.inheritedOwner) ??
                ((snap.data ?? '').isEmpty
                    ? t('roadmap.ownerNone')
                    : t('roadmap.ownerInCharge', {'name': snap.data})),
          ),
        ),
        UrgentAsk(node: node),
        if (node.deadline != null || node.agreement != null) ...[
          heading('roadmap.deadline'),
          DeadlineDetail(node: node, onReload: widget.onReload),
        ],
        if (rollup.leaves > 0) ...[
          const SizedBox(height: Cobalt.space4),
          line(
            t('roadmap.rollup', {
              'done': rollup.done,
              'leaves': rollup.leaves,
              'validated': rollup.validated,
            }),
          ),
        ],
        heading('roadmap.evidence'),
        FutureBuilder(
          future: _evidence,
          builder: (context, snap) {
            if (!snap.hasData) return readGate(snap, _retry);
            if (snap.data!.isEmpty) {
              return line(
                roadmapDoneBecause(t, node) ?? t('roadmap.evidenceNone'),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Cobalt.space1,
              children: [
                for (final e in snap.data!)
                  RoadmapEvidenceLine(
                    e,
                    text: e.detail,
                    style: theme.textTheme.bodyMedium,
                  ),
              ],
            );
          },
        ),
        heading('roadmap.history'),
        FutureBuilder(
          future: _history,
          builder: (context, snap) {
            if (!snap.hasData) return readGate(snap, _retry);
            if (snap.data!.isEmpty) return line(t('roadmap.historyNone'));
            final someone = t('roadmap.someone');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final a in snap.data!)
                  line(
                    '${isoDate(a.createdAt)} · '
                    '${t('roadmap.history.${a.kind == 'delegate' && a.assignedBy != null && a.assignedBy == a.toUserId ? 'took' : a.kind}', {'by': a.assignedByName ?? someone, 'from': a.fromName ?? someone, 'to': a.toName ?? someone})}'
                    '${a.note.isEmpty ? '' : ' — ${a.note}'}',
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
