import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/errors.dart';
import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_modal.dart';
import '../../theme/block_modal_close.dart';
import '../../theme/cobalt.dart';
import 'plan_change_row.dart';

/// Shows [list] with a tick on every change; the person takes some away, then
/// accepts the rest or turns all of it down. Resolves to the decided list, or
/// null when they leave it for later. [nodes] tell what a change replaces.
Future<ChangeList?> showPlanChanges(
  BuildContext context, {
  required ChangeList list,
  required List<RoadmapNode> nodes,
}) async {
  final t = context.read<Appearance>().t;
  final decision = _Decision(context.read<Session>().api, list);
  final body = GlobalKey();
  Future<void> decide({required bool accept}) async {
    final decided = await decision.send(accept: accept);
    final inside = body.currentContext;
    if (decided == null || inside == null || !inside.mounted) return;
    closeModal(inside, decided);
  }

  return showBlockModal<ChangeList>(
    context: context,
    title: t('plan.dialogTitle'),
    body: ListenableBuilder(
      key: body,
      listenable: decision,
      builder: (context, _) => _Changes(decision: decision, nodes: nodes),
    ),
    footer: [
      ListenableBuilder(
        listenable: decision,
        builder: (context, _) => BlockButton(
          label: t('plan.turnDown'),
          variant: BlockButtonVariant.secondary,
          onPressed: decision.busy ? null : () => decide(accept: false),
        ),
      ),
      ListenableBuilder(
        listenable: decision,
        builder: (context, _) => BlockButton(
          label: t('plan.accept', {'n': decision.ticked.length}),
          busy: decision.busy,
          onPressed: decision.busy || decision.ticked.isEmpty
              ? null
              : () => decide(accept: true),
        ),
      ),
    ],
  );
}

/// What the person has ticked, and what the server said against it.
class _Decision extends ChangeNotifier {
  _Decision(this._api, this.list)
    : ticked = {for (var i = 0; i < list.changes.length; i++) i};

  final ApiClient _api;
  final ChangeList list;
  Set<int> ticked;
  bool busy = false;
  Object? error;

  Map<int, String> get problems => switch (error) {
    ApiException(:final problems) => problems,
    _ => const {},
  };

  /// What went with a change when it was unticked, to come back with it.
  final _with = <int, Set<int>>{};

  void tick(int at, bool on) {
    final before = ticked;
    ticked = list.tick(ticked, at, on);
    if (on) {
      for (final i in _with.remove(at) ?? const <int>{}) {
        ticked = list.tick(ticked, i, true);
      }
    } else {
      _with[at] = before.difference(ticked);
    }
    notifyListeners();
  }

  Future<ChangeList?> send({required bool accept}) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      return await _api.decideChanges(
        list.id,
        accept ? ([...ticked]..sort()) : const [],
      );
    } catch (e) {
      error = e;
      return null;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

class _Changes extends StatelessWidget {
  const _Changes({required this.decision, required this.nodes});

  final _Decision decision;
  final List<RoadmapNode> nodes;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final list = decision.list;
    final error = decision.error;
    final body = Theme.of(context).textTheme.bodyMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (list.summary.isNotEmpty) ...[
          Text(list.summary, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Cobalt.space2),
        ],
        Text(t('plan.dialogHint'), style: body),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: Cobalt.space3),
            child: Semantics(
              liveRegion: true,
              child: Text(
                localizedError(error, t),
                style: body?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ),
        for (final (i, change) in list.changes.indexed) ...[
          const Divider(height: Cobalt.space6),
          PlanChangeRow(
            list: list,
            change: change,
            node: nodes.where((n) => n.id == change.taskId).firstOrNull,
            ticked: decision.ticked.contains(i),
            problem: decision.problems[i],
            onTick: decision.busy ? null : (on) => decision.tick(i, on),
          ),
        ],
      ],
    );
  }
}
