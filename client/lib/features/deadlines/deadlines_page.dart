import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../widgets/guarded_action.dart';
import '../project/roadmap_node_detail.dart';
import '../project/roadmap_tree.dart';
import 'deadline_answer.dart';
import 'due.dart';

enum _By { date, person, project }

extension on DeadlineItem {
  DueGroup get due => DueGroup.of(daysLeft);
}

/// Every unfinished task the reader answers for, across workspaces, by due
/// date, person or project, with what waits for their answer on top. The
/// grouping and the filter sit in the address.
class DeadlinesPage extends StatefulWidget {
  const DeadlinesPage({super.key, this.by, this.due});

  final String? by;
  final String? due;

  @override
  State<DeadlinesPage> createState() => _DeadlinesPageState();
}

class _DeadlinesPageState extends State<DeadlinesPage> {
  List<DeadlineItem>? _items;
  Object? _error;

  _By get _by => _By.values.asNameMap()[widget.by] ?? _By.date;
  DueGroup? get _due => DueGroup.values.asNameMap()[widget.due];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await context.read<Session>().api.listDeadlines();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } on Exception catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _go({_By? by, DueGroup? due}) => context.go(
    Uri(
      path: '/deadlines',
      queryParameters: {'by': (by ?? _by).name, 'due': ?due?.name},
    ).toString(),
  );

  /// The task's details, with the way to its own tree.
  Future<void> _open(DeadlineItem item) async {
    RoadmapNodeRead? read;
    final done = await guardWrite(context, () async {
      read = await context.read<Session>().api.readRoadmapNode(item.id);
    });
    if (!done || !mounted) return;
    final node = read!.node;
    await showRoadmapNodeDetail(
      context,
      node,
      inheritedOwner: roadmapInheritedOwner(
        [node],
        node,
        above: read!.ancestors,
        names: {?item.inChargeId: item.inCharge},
      ),
      onReload: _load,
      onFocus: () => context.go(
        '/projects/${item.projectId}/roadmap/${item.id}?view=canvas',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
          child: _body(context),
        ),
      ),
    ),
  );

  Widget _body(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final items = _items;
    if (_error != null) return BlockError(error: _error, onRetry: _load);
    if (items == null) return const BlockLoading();
    final shown = items.where((i) => _due == null || i.due == _due).toList();
    final asked = shown.where((i) => i.answer.isNotEmpty).toList();
    // By date, a task that waits for an answer stands on top only. A person's
    // or a project's list stays whole.
    final rest = _by == _By.date
        ? shown.where((i) => i.answer.isEmpty).toList()
        : shown;
    final rows = [
      _header(items, t),
      if (items.isEmpty)
        BlockEmpty(
          icon: Icons.event_outlined,
          title: t('deadline.emptyTitle'),
          body: t('deadline.emptyBody'),
        ),
      if (asked.isNotEmpty) ...[
        _heading(t('deadline.yourAnswer', {'n': asked.length})),
        for (final i in asked) _row(i, answer: true),
      ],
      ..._groups(rest, t),
    ];
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        Cobalt.space4,
        AppScaffold.utilityHeight + Cobalt.space2,
        Cobalt.space4,
        ProductDock.clearance,
      ),
      itemCount: rows.length,
      itemBuilder: (_, i) => rows[i],
    );
  }

  Widget _header(List<DeadlineItem> items, TFn t) {
    int count(DueGroup g) => items.where((i) => i.due == g).length;
    Widget choices(List<Widget> children) => Wrap(
      spacing: Cobalt.space2,
      runSpacing: Cobalt.space2,
      children: children,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Cobalt.space4,
        children: [
          Semantics(
            header: true,
            child: Text(
              t('deadline.title'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          choices([
            for (final by in _By.values)
              BlockChoice(
                label: t('deadline.by.${by.name}'),
                selected: by == _by,
                onTap: () => _go(by: by, due: _due),
              ),
          ]),
          // One tap shows only that group, a second tap everything again.
          choices([
            for (final g in DueGroup.values)
              if (count(g) > 0 || g == _due)
                BlockChoice(
                  label: '${t('myWork.group.${g.name}')} · ${count(g)}',
                  selected: g == _due,
                  onTap: () => _go(due: g == _due ? null : g),
                ),
          ]),
        ],
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: Cobalt.space4, bottom: Cobalt.space1),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  List<Widget> _groups(List<DeadlineItem> all, TFn t) {
    final groups = <String, List<DeadlineItem>>{};
    for (final i in all) {
      final key = switch (_by) {
        _By.date => i.due.name,
        _By.person => i.inChargeId ?? '',
        _By.project => i.projectId,
      };
      (groups[key] ??= []).add(i);
    }
    int lateIn(List<DeadlineItem> items) =>
        items.where((i) => i.due == DueGroup.late).length;
    // By date the server's order stands; else whoever has most late first.
    final sorted = groups.values.toList();
    if (_by != _By.date) {
      sorted.sort((a, b) => lateIn(b).compareTo(lateIn(a)));
    }
    return [
      for (final items in sorted) ...[
        _heading(
          [
            switch (_by) {
              _By.date => t('myWork.group.${items.first.due.name}'),
              _By.person when items.first.inCharge.isEmpty => t(
                'roadmap.ownerNone',
              ),
              _By.person => items.first.inCharge,
              _By.project => items.first.projectName,
            },
            '${items.length}',
            if (_by != _By.date && lateIn(items) > 0)
              t('deadline.lateCount', {'n': lateIn(items)}),
          ].join(' · '),
        ),
        for (final i in items) _row(i),
      ],
    ];
  }

  Widget _row(DeadlineItem item, {bool answer = false}) => DeadlineRow(
    key: ValueKey((item.id, answer)),
    item: item,
    onOpen: () => _open(item),
    onAnswered: answer ? (_) => _load() : null,
  );
}

/// One task as a line: its title, who is in charge, where it sits and when it
/// is due. With [onAnswered] the answers to its date sit below it.
class DeadlineRow extends StatelessWidget {
  const DeadlineRow({
    super.key,
    required this.item,
    required this.onOpen,
    this.onAnswered,
  });

  final DeadlineItem item;
  final VoidCallback onOpen;
  final Future<void> Function(RoadmapNode node)? onAnswered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.watch<Appearance>().t;
    final daysLeft = item.daysLeft;
    final agreement = item.agreement;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Cobalt.space2),
                child: Row(
                  children: [
                    ShadeMark(status: item.status),
                    const SizedBox(width: Cobalt.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.title, style: theme.textTheme.titleSmall),
                          Text(
                            [
                              if (item.inCharge.isNotEmpty) item.inCharge,
                              [item.projectName, ...item.path].join(' › '),
                              if (onAnswered == null &&
                                  (agreement?.agreed ?? false))
                                t('deadline.agreed'),
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    if (onAnswered == null) DeadlineMark(agreement),
                    if (daysLeft != null) ...[
                      const SizedBox(width: Cobalt.space2),
                      DueChip(daysLeft: daysLeft, date: item.deadline!),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (onAnswered case final onAnswered? when agreement != null)
          Padding(
            padding: const EdgeInsets.only(
              left: Cobalt.space8,
              bottom: Cobalt.space3,
            ),
            child: DeadlineAnswer(
              nodeId: item.id,
              deadline: item.deadline,
              agreement: agreement,
              canWrite: true, // the list holds what the reader manages
              onAnswered: onAnswered,
            ),
          ),
      ],
    );
  }
}
