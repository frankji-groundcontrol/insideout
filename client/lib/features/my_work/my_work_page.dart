import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../access/ask_access.dart';
import '../project/roadmap_glance_lines.dart';
import 'my_work_coach.dart';
import 'my_work_data.dart';
import 'my_work_detail.dart';
import 'my_work_row.dart';

enum _Angle { tree, date, waiting }

/// Every task the person is in charge of, across projects, as a tree, by due
/// date, or by what waits on others. The angle and the open task sit in the
/// address, so a link opens a task and Back closes it.
class MyWorkPage extends StatefulWidget {
  const MyWorkPage({super.key, this.view, this.taskId});

  final String? view;
  final String? taskId;

  @override
  State<MyWorkPage> createState() => _MyWorkPageState();
}

class _MyWorkPageState extends State<MyWorkPage> with FollowsAlerts {
  MyWork? _work;
  Object? _error;
  final _open = <String>{};

  /// Counts the reads, so an open task reads its history again after one.
  var _loads = 0;

  _Angle get _angle => _Angle.values.firstWhere(
    (a) => a.name == widget.view,
    orElse: () => _Angle.tree,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Future<void> onAlerts() => _load(quiet: true);

  /// [quiet]: nobody asked for it, so a failure leaves the page as it is.
  Future<void> _load({bool quiet = false}) async {
    final session = context.read<Session>();
    try {
      final work = await MyWork.load(session.api, session.user?.id ?? '');
      if (!mounted) return;
      setState(() {
        // A single tree starts unfolded: there is nothing to choose between.
        if (_loads == 0 && work.roots.length == 1) {
          _open.add(work.roots.single.read.node.id);
        }
        _loads++;
        _work = work;
        _error = null;
      });
    } on Exception catch (e) {
      if (mounted && !quiet) setState(() => _error = e);
    }
  }

  void _go({_Angle? angle, String? task}) => context.go(
    Uri(
      path: '/my-work',
      queryParameters: {'view': (angle ?? _angle).name, 'task': ?task},
    ).toString(),
  );

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: Stack(
      children: [
        SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: Cobalt.contentMaxWidth,
              ),
              child: _body(context),
            ),
          ),
        ),
        if (_work case final work? when work.roots.isNotEmpty)
          Positioned.fill(
            child: MyWorkCoach(
              work: work,
              taskId: widget.taskId,
              onOpen: (id) => _go(task: id),
              onChanged: _load,
            ),
          ),
      ],
    ),
  );

  Widget _body(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final work = _work;
    if (_error != null) return BlockError(error: _error, onRetry: _load);
    if (work == null) return const BlockLoading();
    if (work.roots.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          Cobalt.space4,
          AppScaffold.utilityHeight + Cobalt.space2,
          Cobalt.space4,
          ProductDock.clearance,
        ),
        children: [
          Semantics(
            header: true,
            child: Text(
              t('home.myWork'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: Cobalt.space8),
          BlockEmpty(
            icon: Icons.account_tree_outlined,
            title: t('myWork.emptyTitle'),
            body: t('myWork.emptyBody'),
          ),
        ],
      );
    }
    final wide = MediaQuery.sizeOf(context).width >= Cobalt.bpWide;
    final detail = widget.taskId == null ? null : _detail(work, t);
    if (!wide && detail != null) return detail;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _list(work, t)),
        if (detail != null) SizedBox(width: 440, child: detail),
      ],
    );
  }

  /// The open task; a task that left the person's trees says so.
  Widget _detail(MyWork work, TFn t) {
    final node = work.task(widget.taskId);
    final phone = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        Cobalt.space4,
        AppScaffold.utilityHeight + Cobalt.space2 + (phone ? 64 : 0),
        Cobalt.space4,
        ProductDock.clearance,
      ),
      children: [
        if (node == null)
          BlockEmpty(
            title: t('myWork.goneTitle'),
            body: t('myWork.goneBody'),
            action: BlockButton(label: t('common.close'), onPressed: _go),
          )
        else
          MyWorkDetail(
            key: ValueKey(node.id),
            work: work,
            node: node,
            onReload: _load,
            onClose: _go,
          ),
      ],
    );
  }

  Widget _list(MyWork work, TFn t) {
    final rows = switch (_angle) {
      _Angle.tree => _treeRows(work),
      _Angle.date => _dateRows(work, t),
      _Angle.waiting => _waitingRows(work, t),
    };
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        Cobalt.space4,
        AppScaffold.utilityHeight + Cobalt.space2,
        Cobalt.space4,
        ProductDock.clearance,
      ),
      itemCount: rows.length + 1,
      itemBuilder: (_, i) => i == 0 ? _header(t) : rows[i - 1],
    );
  }

  Widget _header(TFn t) => Padding(
    padding: const EdgeInsets.only(bottom: Cobalt.space4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  t('home.myWork'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ),
            BlockButton(
              label: t('deadline.title'),
              icon: Icons.event_outlined,
              size: BlockButtonSize.sm,
              variant: BlockButtonVariant.secondary,
              onPressed: () => context.go('/deadlines'),
            ),
          ],
        ),
        const SizedBox(height: Cobalt.space4),
        Wrap(
          spacing: Cobalt.space2,
          runSpacing: Cobalt.space2,
          children: [
            for (final angle in _Angle.values)
              BlockChoice(
                label: t(switch (angle) {
                  _Angle.tree => 'myWork.tree',
                  _Angle.date => 'myWork.byDate',
                  _Angle.waiting => 'myWork.waiting',
                }),
                selected: angle == _angle,
                onTap: () => _go(angle: angle, task: widget.taskId),
              ),
          ],
        ),
      ],
    ),
  );

  MyWorkRow _row(
    MyWork work,
    RoadmapNode node, {
    int? depth,
    VoidCallback? onToggle,
    String? note,
  }) => MyWorkRow(
    key: ValueKey(node.id),
    work: work,
    node: node,
    depth: depth,
    selected: node.id == widget.taskId,
    onOpen: () => _go(task: node.id),
    open: _open.contains(node.id),
    onToggle: onToggle,
    note: note,
  );

  List<Widget> _treeRows(MyWork work) => [
    for (final (:node, :depth) in work.lines(_open))
      _row(
        work,
        node,
        depth: depth,
        note: depth == 0 ? work.pathOf(node).join(' › ') : null,
        onToggle: work.childrenOf(node).isEmpty
            ? null
            : () => setState(() {
                if (!_open.remove(node.id)) _open.add(node.id);
              }),
      ),
  ];

  List<Widget> _dateRows(MyWork work, TFn t) {
    final groups = work.byDate();
    if (groups.values.every((g) => g.isEmpty)) {
      return [
        BlockEmpty(title: t('myWork.allDone'), body: t('myWork.allDoneBody')),
      ];
    }
    return [
      for (final MapEntry(key: group, value: nodes) in groups.entries)
        if (nodes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: Cobalt.space4),
            child: Semantics(
              header: true,
              child: Text(
                '${t('myWork.group.${group.name}')} · ${nodes.length}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          for (final n in nodes)
            _row(work, n, note: work.pathOf(n).join(' › ')),
        ],
    ];
  }

  List<Widget> _waitingRows(MyWork work, TFn t) {
    final waiting = work.waiting();
    if (waiting.isEmpty) {
      return [
        BlockEmpty(
          title: t('myWork.notWaiting'),
          body: t('myWork.notWaitingBody'),
        ),
      ];
    }
    return [
      for (final (:node, :on) in waiting) ...[
        _row(
          work,
          node,
          note: t('roadmap.waitsOn', {'titles': roadmapLinkNames(t, on)}),
        ),
        Padding(
          padding: const EdgeInsets.only(left: MyWorkRow.textInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MyWorkBlockers(on, onReload: _load),
              AskAccessToLinks(on),
            ],
          ),
        ),
      ],
    ];
  }
}
