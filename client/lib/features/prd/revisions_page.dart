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
import '../access/ask_access.dart';
import 'history_access.dart';
import 'restore_flow.dart';
import 'revisions_table.dart';
import 'snapshot_flow.dart';

class RevisionsPage extends StatelessWidget {
  const RevisionsPage({super.key, required this.prdId, this.revision});

  final String prdId;

  /// The revision to open at; the newest when it is not in the list.
  final int? revision;

  @override
  Widget build(BuildContext context) => HistoryAccess(
    action: HistoryAction.snapshot,
    prdId: prdId,
    builder: (allowed, prd) => RevisionsContent(
      prdId: prdId,
      canSnapshot: allowed,
      prd: prd,
      revision: revision,
    ),
  );
}

class RevisionsContent extends StatefulWidget {
  const RevisionsContent({
    super.key,
    required this.prdId,
    required this.canSnapshot,
    this.prd,
    this.revision,
  });

  final String prdId;
  final bool canSnapshot;
  final Prd? prd;
  final int? revision;

  @override
  State<RevisionsContent> createState() => _RevisionsContentState();
}

class _RevisionsContentState extends State<RevisionsContent> {
  late Future<List<PrdRevision>> _future;
  late int? selected = widget.revision;

  /// The PRD a restore answered, newer than the page's.
  Prd? restored;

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
      selected = null;
      _reload();
    }),
  );

  Future<void> _restore(Prd prd, PrdRevision revision) async {
    final fresh = await restoreRevision(context, prd, revision);
    if (fresh == null || !mounted) return;
    setState(() {
      restored = fresh;
      selected = null;
      _reload();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return AppScaffold(
      title: l10n.t('prd.revisionHistory'),
      paintTitle: true,
      body: FutureBuilder<List<PrdRevision>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return pageGate(
              snap,
              () => setState(_reload),
              kind: PageKind.prd,
              id: widget.prdId,
            );
          }
          final revisions = snap.data!;
          final prd = restored ?? widget.prd;
          if (revisions.isEmpty) {
            return BlockEmpty(
              icon: Icons.history,
              title: l10n.t('prd.emptyRevisions'),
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
          return RevisionsTable(
            prd: prd,
            revisions: revisions,
            selected: revisions.firstWhere(
              (r) => r.revision == selected,
              orElse: () => revisions.first,
            ),
            onSelect: (revision) => setState(() => selected = revision),
            onSnapshot: widget.canSnapshot ? _snapshot : null,
            readFirst: widget.revision != null,
            onRestore: prd != null && prd.access != 'view'
                ? (revision) => _restore(prd, revision)
                : null,
          );
        },
      ),
    );
  }
}
