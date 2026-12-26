import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/cobalt.dart';
import '../access/ask_access.dart';
import 'audience_selector.dart';
import 'history_access.dart';
import 'versions_commit_dialog.dart';
import 'versions_stack.dart';

/// Versions page: the human Commit as a centered fanned stack.
class VersionsPage extends StatelessWidget {
  const VersionsPage({super.key, required this.prdId});

  final String prdId;

  @override
  Widget build(BuildContext context) => HistoryAccess(
    action: HistoryAction.commit,
    prdId: prdId,
    builder: (allowed, prd) =>
        VersionsContent(prdId: prdId, canCommit: allowed, prdTitle: prd?.title),
  );
}

class VersionsContent extends StatefulWidget {
  const VersionsContent({
    super.key,
    required this.prdId,
    required this.canCommit,
    this.prdTitle,
  });

  final String prdId;
  final bool canCommit;
  final String? prdTitle;

  @override
  State<VersionsContent> createState() => _VersionsContentState();
}

class _VersionsContentState extends State<VersionsContent> {
  late Future<List<PrdCommit>> _commits;
  late Future<PrdReadiness> _readiness;
  late Future<List<Object>> _both;
  String audience = 'decision';
  String? selectedId;

  @override
  void initState() {
    super.initState();
    context.read<LoopFocus>().rememberPrd(widget.prdId);
    _reload();
  }

  void _reload() {
    final api = context.read<Session>().api;
    _commits = api.listPrdCommits(widget.prdId);
    _readiness = api.prdReadiness(widget.prdId);
    // Cached: rebuilding the wait on every setState used to drop the stack
    // back to its loading state on a plain selection change.
    _both = Future.wait<Object>([_readiness, _commits]);
    _commits.then((commits) {
      if (!mounted) return;
      context.read<LoopFocus>().rememberPrd(
        widget.prdId,
        committed: commits.isNotEmpty,
      );
    }, onError: (_) {});
  }

  Future<void> _commitDialog() async {
    Map<String, AudienceReadiness> readiness;
    try {
      readiness = (await _readiness).audiences;
    } catch (_) {
      readiness = const {};
    }
    // Per audience: the dialog lets the reader change it after it opens.
    List<String> carry(String a) => readiness[a]?.carryIntoCommit ?? const [];
    if (!mounted) return;
    final api = context.read<Session>().api;
    late final PrdCommit made;
    final done = await showVersionsCommit(
      context: context,
      prdId: widget.prdId,
      initialAudience: audience,
      carryCounts: {for (final a in versionAudiences) a: carry(a).length},
      write: (form) async => made = await api.commitPrd(
        widget.prdId,
        name: form.name,
        audience: form.audience,
        summary: form.summary,
        unresolved: carry(form.audience),
        note: form.note,
      ),
    );
    if (!done || !mounted) return;
    setState(() {
      selectedId = made.id;
      _reload();
    });
    if (made.diffCounts.values.any((n) => n > 0)) await _offerPlan();
  }

  /// A commit may leave the plan made from this PRD behind.
  Future<void> _offerPlan() async {
    final api = context.read<Session>().api;
    final String? project;
    try {
      project = (await api.getPrd(widget.prdId)).projectId;
      if (project == null || (await api.listRoadmap(project)).isEmpty) return;
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final t = context.read<Appearance>().t;
    final router = GoRouter.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t('plan.afterCommit')),
        duration: const Duration(seconds: 12),
        action: SnackBarAction(
          label: t('plan.seeNeeds'),
          onPressed: () => router.go('/projects/$project/roadmap?ask=commit'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: context.watch<Appearance>().t('versions.entry'),
      paintTitle: true,
      titleInset: MediaQuery.sizeOf(context).width < Cobalt.bpNarrow
          ? Cobalt.space4
          : Cobalt.space6,
      body: FutureBuilder<List<Object>>(
        future: _both,
        builder: (context, snap) {
          if (!snap.hasData) {
            return pageGate(
              snap,
              () => setState(_reload),
              kind: PageKind.prd,
              id: widget.prdId,
            );
          }
          final readiness = snap.data![0] as PrdReadiness;
          final commits = snap.data![1] as List<PrdCommit>;
          final selected = commits.cast<PrdCommit?>().firstWhere(
            (c) => c!.id == selectedId,
            orElse: () => commits.isEmpty ? null : commits.first,
          );
          return VersionsStack(
            prdId: widget.prdId,
            prdTitle: widget.prdTitle,
            commits: commits,
            selected: selected,
            readiness: readiness,
            audience: audience,
            onSelect: (id) => setState(() => selectedId = id),
            onAudience: (a) => setState(() => audience = a),
            onCommit: widget.canCommit ? _commitDialog : null,
          );
        },
      ),
    );
  }
}
