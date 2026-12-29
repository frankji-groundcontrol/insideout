import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../session/session.dart';
import '../../theme/block_form.dart';
import '../../theme/block_state.dart';
import '../workspace/block_refresh.dart';
import 'bookmarks_section.dart';
import 'dashboard_data.dart';
import 'home_field.dart';
import 'my_work_section.dart';

typedef _DashboardBundle = ({
  List<Workspace> workspaces,
  DashboardSummary summary,
});

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<List<Workspace>> _workspacesFuture;
  late Future<List<MyRoadmapRoot>> _myWorkFuture;
  DashboardSummary _summary = const DashboardSummary();

  /// How many of the person's tasks press; null when that could not be read.
  int? _pressedRoots = 0;
  Set<String> _myWorkIds = const {};
  var _summarySeq = 0;

  @override
  void initState() {
    super.initState();
    _workspacesFuture = _fetchWorkspaces();
    _myWorkFuture = _fetchMyWork(_summarySeq);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bookmarks = context.read<BookmarksController?>();
      if (bookmarks != null && bookmarks.loaded && !bookmarks.loading) {
        bookmarks.refresh();
      }
    });
  }

  Future<List<MyRoadmapRoot>> _fetchMyWork(int seq) =>
      context.read<Session>().api.listMyRoadmap().then((roots) {
        if (mounted && seq == _summarySeq) {
          final count = roots.where((r) => r.pressed).length;
          final ids = {for (final r in roots) r.read.node.id};
          setState(() {
            _pressedRoots = count;
            _myWorkIds = ids;
            _summary = _summary.withPressedRoots(count);
          });
        }
        return roots;
      }, onError: (Object _) {
        if (mounted && seq == _summarySeq) {
          setState(() {
            _pressedRoots = null;
            _myWorkIds = const {};
            _summary = _summary.withPressedRoots(null);
          });
        }
        return const <MyRoadmapRoot>[];
      });

  Future<List<Workspace>> _fetchWorkspaces() async {
    final api = context.read<Session>().api;
    final seq = ++_summarySeq;
    final list = await api.listWorkspaces();
    if (!mounted || seq != _summarySeq) return list;
    context.read<LoopFocus>().nothingYet = list.isEmpty;
    loadDashboardSummary(api, list).then((summary) {
      if (mounted && seq == _summarySeq) {
        setState(() => _summary = summary.withPressedRoots(_pressedRoots));
      }
    });
    return list;
  }

  Future<void> _reload() async {
    setState(() {
      _pressedRoots = 0;
      _summary = const DashboardSummary();
      _workspacesFuture = _fetchWorkspaces();
      _myWorkFuture = _fetchMyWork(_summarySeq);
    });
    await Future.wait([
      _workspacesFuture,
      ?context.read<BookmarksController?>()?.refresh(),
    ]);
  }

  Future<String?> _create() async {
    final t = context.read<Appearance>().t;
    final api = context.read<Session>().api;
    String? createdId;
    await showBlockForm(
      context: context,
      title: t('workspace.createTitle'),
      confirmLabel: t('workspace.create'),
      fields: [
        BlockFormField(
          label: t('workspace.createNamePlaceholder'),
          required: true,
          maxLength: 200,
        ),
      ],
      onSubmit: (values) async =>
          createdId = (await api.createWorkspace(values.first.trim(), '')).id,
    );
    if (createdId == null || !mounted) return null;
    await _reload();
    return createdId;
  }

  Future<void> _join() async {
    final t = context.read<Appearance>().t;
    final api = context.read<Session>().api;
    final values = await showBlockForm(
      context: context,
      title: t('workspace.joinTitle'),
      confirmLabel: t('workspace.join'),
      fields: [
        BlockFormField(
          label: t('workspace.joinCodePlaceholder'),
          required: true,
        ),
      ],
      onSubmit: (values) => api.joinWorkspace(values.first.trim()),
      errorText: (error) => switch (error) {
        ApiException(status: 404) => t('workspace.joinNotFound'),
        ApiException(status: 409) => t('workspace.joinAlready'),
        _ => null,
      },
    );
    if (values != null && mounted) await _reload();
  }

  void _openWorkspace(Workspace w) {
    context.read<LoopFocus>().rememberWorkspace(w.id);
    context.go('/workspace/${w.id}');
  }

  void _openIdeas(String workspaceId) {
    context.read<LoopFocus>().rememberWorkspace(workspaceId);
    context.go('/workspace/$workspaceId/ideas');
  }

  void _openPrd(String prdId) {
    context.read<LoopFocus>().rememberPrd(prdId);
    context.go('/prd/$prdId');
  }

  void _openProject(String projectId) {
    context.read<LoopFocus>().rememberProject(projectId);
    context.go('/projects/$projectId');
  }

  Future<void> _capture(List<Workspace> list) async {
    if (list.isEmpty) {
      final id = await _create();
      if (id == null || !mounted) return;
      _openIdeas(id);
      return;
    }
    _openIdeas(list.first.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return AppScaffold(
      body: FutureBuilder<List<Workspace>>(
        future: _workspacesFuture,
        builder: (context, snap) {
          if (!snap.hasData) return readGate(snap, _reload);
          final data = (workspaces: snap.data!, summary: _summary);
          return _buildBody(l10n, data);
        },
      ),
    );
  }

  Widget _buildBody(Appearance l10n, _DashboardBundle data) {
    final generation = _summarySeq;
    return BlockRefresh(
      label: l10n.t('common.refresh'),
      onRefresh: _reload,
      child: HomeField(
        workspaces: data.workspaces,
        summary: data.summary,
        onCreate: _create,
        onJoin: _join,
        onOpen: _openWorkspace,
        onOpenIdeas: _openIdeas,
        onOpenPrd: _openPrd,
        onOpenProject: _openProject,
        onCapture: () => _capture(data.workspaces),
        onRetry: _reload,
        bookmarks: BookmarksSection(excludeIds: _myWorkIds),
        myWork: MyWorkSection(
          key: ValueKey(generation),
          future: _myWorkFuture,
        ),
      ),
    );
  }
}
