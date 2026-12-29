import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/models.dart';
import '../../coach_agent/agent_worker.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import '../../widgets/rich_markdown_inline.dart';
import '../prd/coach_plan_side.dart';
import '../prd/coach_chat.dart';
import '../prd/coach_conversation.dart';
import '../prd/coach_draft.dart';
import '../prd/coach_history.dart';
import '../prd/coach_side.dart';
import '../prd/coach_window.dart';
import 'plan_card.dart';
import 'plan_changes_dialog.dart';
import 'roadmap_controller.dart';
import 'roadmap_window_layer.dart';

/// Consume the prompt once, keeping the view and other link state.
String consumePlanAsk(Uri location) {
  final query = {...location.queryParametersAll}..remove('ask');
  return Uri(
    path: location.path,
    queryParameters: query.isEmpty ? null : query,
    fragment: location.hasFragment ? location.fragment : null,
  ).toString();
}

/// Keep cross-branch suggestions intact, including their original indices.
bool touchesTree(ChangeList list, Set<String>? tree) =>
    tree == null ||
    list.changes.any(
      (c) =>
          tree.contains(c.taskId) ||
          tree.contains(c.parentId) ||
          tree.contains(c.onId),
    );

/// The coach as the plan's project manager, as a bubble over the roadmap: the
/// person's chats about this project, what needs attention in it, and the lists
/// of changes that wait for their answer.
class PlanCoach extends StatefulWidget {
  const PlanCoach({
    super.key,
    required this.controller,
    this.ask,
    this.startOpen = false,
    this.mine,
    this.project,
    this.onSwitch,
    this.onStarted,
    this.onChanged,
    this.openWorker = CoachSide.platformWorker,
  });

  final RoadmapController controller;

  /// Opens the window and sends this in a new chat.
  final String? ask;
  final bool startOpen;

  /// On My Work: the tasks of this project the person is in charge of, the
  /// project's name when there are several, and the way to another one.
  final List<String>? mine;
  final String? project;
  final VoidCallback? onSwitch;

  /// The window opened its chat.
  final VoidCallback? onStarted;

  /// The plan was changed from here.
  final Future<void> Function()? onChanged;

  /// Null where no agent can run: then only the lists and the check show.
  final OpenAgentWorker? openWorker;

  @override
  State<PlanCoach> createState() => _PlanCoachState();
}

class _PlanCoachState extends State<PlanCoach>
    with CoachConversation<PlanCoach> {
  List<ChangeList> lists = const [];
  Set<String>? _tree;
  List<PlanFinding> findings = const [];

  String? _ask;
  bool _failed = false;
  Timer? _soon;

  RoadmapController get _c => widget.controller;
  String get _project => _c.projectId;

  @override
  Future<Conversation?> latestChat(ApiClient api) async =>
      (await api.listProjectConversations(_project)).firstOrNull;

  @override
  Future<Conversation> firstChat(ApiClient api, String locale) async =>
      (_ask == null ? await latestChat(api) : null) ??
      await anotherChat(api, locale);

  @override
  Future<Conversation> anotherChat(ApiClient api, String locale) =>
      api.newProjectConversation(_project, locale);

  @override
  void initState() {
    super.initState();
    _ask = widget.ask;
    if (_ask != null) WidgetsBinding.instance.addPostFrameCallback(_once);
    _c.changes.addListener(_planMoved);
    unawaited(_look());
  }

  /// Takes the question out of the address, so a reload does not ask it again.
  void _once(Duration _) {
    if (!mounted) return;
    final router = GoRouter.maybeOf(context);
    final at = router?.state.uri;
    if (at != null) unawaited(router!.replace(consumePlanAsk(at)));
  }

  @override
  void dispose() {
    _soon?.cancel();
    _c.changes.removeListener(_planMoved);
    super.dispose();
  }

  /// Someone is at work on the plan: looks again once it is quiet.
  void _planMoved() {
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), _look);
  }

  /// What waits here. Unread, it leaves what is on screen.
  Future<void> _look() async {
    final api = context.read<Session>().api;
    final root = _c.rootId;
    final check = root == null
        ? api.planCheck(_project)
        : api.planSubtreeCheck(_project, root);
    await Future.wait([
      api
          .changeLists(_project)
          .then((l) async {
            if (!mounted) return;
            final tree = root == null
                ? null
                : {for (final node in await _c.nodes) node.id};
            if (!mounted) return;
            setState(() {
              lists = l;
              _tree = tree;
            });
          })
          .catchError((_) => null),
      check
          .then((f) => mounted ? setState(() => findings = f) : null)
          .catchError((_) => null),
    ]);
  }

  Future<void> _reloaded() async {
    await Future.wait([
      _c.reload().catchError((_) {}),
      _look(),
      ?widget.onChanged?.call(),
    ]);
  }

  Future<void> _begin() async {
    widget.onStarted?.call();
    setState(() => _failed = false);
    await startCoach();
    if (mounted) setState(() => _failed = conversation == null);
  }

  @override
  void setCoachBusy(bool busy) {
    if (busy) _ask = null; // it is on its way
    super.setCoachBusy(busy);
  }

  Future<void> _review(ChangeList list) async {
    final nodes = await _c.projectNodes.catchError((_) => <RoadmapNode>[]);
    if (!mounted) return;
    final decided = await showPlanChanges(context, list: list, nodes: nodes);
    if (decided == null || !mounted) return;
    await _reloaded();
  }

  Future<void> _undo(ChangeList list) async {
    final api = context.read<Session>().api;
    final done = await guardWrite(
      context,
      () => api.undoChanges(list.id),
      failedKey: 'plan.undoFailed',
    );
    if (!done || !mounted) return;
    await _reloaded();
  }

  /// Opens a task of this project where the person is; anything else is a page.
  void _openPath(BuildContext context, String path) {
    final task = '/projects/$_project/roadmap/';
    final scope = RoadmapWindowScope.maybeOf(context);
    if (path.startsWith(task) && scope != null) {
      final id = path.substring(task.length).split('?').first.split('#').first;
      scope.open(id);
      return;
    }
    GoRouter.maybeOf(context)?.go(path);
  }

  @override
  Widget build(BuildContext context) {
    final chat = conversation;
    final api = context.read<Session>().api;
    return CoachWindow(
      title: 'coach.planTitle',
      startOpen: widget.startOpen || widget.ask != null,
      nudge:
          _openLists.isNotEmpty ||
          findings.any((f) => f.kind == 'prd_changed') ||
          CoachDraft.waits(context, _project, messages),
      replies: messages.where((m) => m.role != 'user').length,
      chatTitle: chat?.title,
      onNewChat: chat != null && messages.isNotEmpty ? newChat : null,
      busy: coachBusy,
      chats: chat == null
          ? null
          : (back) => CoachHistory(
              load: (search) =>
                  api.listProjectConversations(_project, search: search),
              openId: chat.id,
              busy: coachBusy,
              onOpen: openChat,
              onRename: renameChat,
              onDelete: deleteChat,
              onBack: back,
            ),
      child: Builder(
        builder: (context) => MarkdownPaths(
          open: (path) => _openPath(context, path),
          child: CoachSide(
            openWorker: widget.openWorker,
            conversation: chat,
            messages: messages,
            onPrdDrafted: () async {},
            onMessage: addMessage,
            onMessageDropped: dropMessage,
            onTurnDone: refreshConversation,
            onBusy: setCoachBusy,
            plan: PlanSide(
              rootId: _c.rootId,
              mine: widget.mine,
              ask: _ask,
              onProposed: _look,
              card: _card,
            ),
            classic: () => widget.openWorker == null
                ? _withoutAgent()
                : _Start(failed: _failed, onStart: _begin),
          ),
        ),
      ),
    );
  }

  Iterable<ChangeList> get _openLists =>
      lists.where((l) => l.open && touchesTree(l, _tree));

  ChangeList? get _undoable {
    // Undo order belongs to the project, even in a task view.
    final last = ChangeList.undoable(lists, DateTime.now());
    return last != null && touchesTree(last, _tree) ? last : null;
  }

  Widget _card(double maxText, ValueChanged<String>? send) => PlanCard(
    project: widget.project,
    onSwitch: coachBusy ? null : widget.onSwitch,
    open: _openLists.toList(),
    made: _undoable,
    findings: findings,
    maxText: maxText,
    onReview: _review,
    onUndo: _undo,
    onAsk: send,
  );

  /// The phone apps run no agent yet, but the lists and the check are theirs.
  Widget _withoutAgent() => LayoutBuilder(
    builder: (context, box) => ListView(
      padding: const EdgeInsets.symmetric(vertical: Cobalt.space6),
      children: [
        CoachLine(context.watch<Appearance>().t('coach.planInBrowser')),
        const SizedBox(height: Cobalt.space4),
        _card(box.maxHeight * 0.6, null),
      ],
    ),
  );
}

/// Opens the person's chat as soon as the window first shows.
class _Start extends StatefulWidget {
  const _Start({required this.failed, required this.onStart});

  final bool failed;
  final VoidCallback onStart;

  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onStart();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.failed) return const BlockLoading();
    final t = context.watch<Appearance>().t;
    return Center(
      child: CoachLine(
        t('coach.planUnopened'),
        label: t('common.retry'),
        onTap: widget.onStart,
      ),
    );
  }
}
