import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import 'history_access.dart';
import 'revisions_table.dart';
import 'snapshot_flow.dart';

class RevisionsPage extends StatelessWidget {
  const RevisionsPage({super.key, required this.prdId});

  final String prdId;

  @override
  Widget build(BuildContext context) => HistoryAccess(
    action: HistoryAction.snapshot,
    prdId: prdId,
    builder: (allowed) => RevisionsContent(prdId: prdId, canSnapshot: allowed),
  );
}

class RevisionsContent extends StatefulWidget {
  const RevisionsContent({
    super.key,
    required this.prdId,
    required this.canSnapshot,
  });

  final String prdId;
  final bool canSnapshot;

  @override
  State<RevisionsContent> createState() => _RevisionsContentState();
}

class _RevisionsContentState extends State<RevisionsContent> {
  late Future<List<PrdRevision>> _future;
  String? selectedId;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _future = context.read<Session>().api.listRevisions(widget.prdId);
  }

  Future<void> _snapshot() => showSnapshotRevision(
    context,
    prdId: widget.prdId,
    onCreated: () => setState(() {
      selectedId = null;
      _reload();
    }),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return AppScaffold(
      title: l10n.t('prd.revisionsTitle'),
      paintTitle: true,
      body: FutureBuilder<List<PrdRevision>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return readGate(snap, () => setState(_reload));
          }
          final revisions = snap.data!;
          if (revisions.isEmpty) {
            return BlockEmpty(
              icon: Icons.history,
              title: l10n.t('prd.snapshotLabel'),
              body: l10n.t('prd.emptyRevisions'),
              action: Wrap(
                spacing: Cobalt.space2,
                runSpacing: Cobalt.space2,
                alignment: WrapAlignment.center,
                children: [
                  if (widget.canSnapshot)
                    BlockButton(
                      key: const Key('revisions-snapshot'),
                      label: l10n.t('prd.snapshotRevision'),
                      icon: Icons.add,
                      onPressed: _snapshot,
                    ),
                  BlockButton(
                    label: l10n.t('prd.backToPrd'),
                    variant: BlockButtonVariant.secondary,
                    onPressed: () => context.go('/prd/${widget.prdId}'),
                  ),
                ],
              ),
            );
          }
          final selected = revisions.cast<PrdRevision?>().firstWhere(
            (r) => r!.id == selectedId,
            orElse: () => revisions.first,
          )!;
          return RevisionsTable(
            revisions: revisions,
            selected: selected,
            onSelect: (id) => setState(() => selectedId = id),
            onSnapshot: widget.canSnapshot ? _snapshot : null,
          );
        },
      ),
    );
  }
}
