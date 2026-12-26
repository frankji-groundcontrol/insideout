import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/errors.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../session/session.dart';
import '../../theme/block_state.dart';
import '../access/ask_access.dart';
import '../access/page_access_dialog.dart';
import '../access/still_open.dart';
import 'coach_conversation.dart';
import 'coach_draft.dart';
import 'coach_history.dart';
import 'coach_panel.dart';
import 'coach_side.dart';
import 'coach_unanswered.dart';
import 'coach_window.dart';
import 'prd_closed.dart';
import 'prd_desk.dart';
import 'prd_life.dart';
import 'prd_save_bar.dart';
import 'prd_writes.dart';
import 'unsaved_edits.dart';

class PrdPage extends StatefulWidget {
  const PrdPage({super.key, required this.id, this.section});

  final String id;

  /// The section to open at.
  final String? section;

  @override
  State<PrdPage> createState() => _PrdPageState();
}

class _PrdPageState extends State<PrdPage>
    with
        CoachConversation<PrdPage>,
        PrdWrites<PrdPage>,
        PrdLife<PrdPage>,
        StillOpen<PrdPage> {
  @override
  String get prdId => widget.id;

  @override
  Future<Conversation?> latestChat(ApiClient api) =>
      api.conversationForPrd(widget.id);

  @override
  Future<Conversation> firstChat(ApiClient api, String locale) =>
      api.startPrdConversation(widget.id, locale);

  @override
  Future<Conversation> anotherChat(ApiClient api, String locale) =>
      api.newConversation(widget.id, locale);

  @override
  Prd? prd;
  // The viewer's role in the PRD's workspace; null until it is known.
  String? myRole;
  // Whether they may write the roadmap this PRD is linked to; null likewise.
  bool? planWriter;
  Object? error;
  bool loading = true;
  List<PrdTask> tasks = const [];
  int _coachAsked = 0;
  int findings = 0; // open points of the last review: news for the bubble too
  late final HasEdits _hasEdits = editors.holdsEdits;

  @override
  void initState() {
    super.initState();
    context.read<LoopFocus>().rememberPrd(widget.id);
    watchEdits(_hasEdits);
    _load();
  }

  @override
  void dispose() {
    unwatchEdits(_hasEdits);
    editors.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = context.read<Session>().api;
    final focus = context.read<LoopFocus>();
    try {
      final loaded = await api.getPrd(widget.id);
      final conv = await latestChat(api);
      var msgs = <ChatMessage>[];
      if (conv != null) msgs = await api.listMessages(conv.id);
      // The fetches can outlive the page: writing a disposed controller or
      // seeding the focus store for a departed page is the race 2bb4999
      // closed for onStageChanged — nothing below runs once unmounted.
      if (!mounted) return;
      editors.show(loaded);
      focus.rememberWorkspace(loaded.workspaceId);
      if (loaded.projectId != null) {
        focus.rememberProject(
          loaded.projectId!,
          workspaceId: loaded.workspaceId,
        );
      }
      setState(() {
        prd = loaded;
        conversation = conv;
        messages = msgs;
        error = null;
        loading = false;
      });
      // After the page is up: it never waits on the role or the tasks.
      unawaited(_loadRole(api, loaded));
      unawaited(_loadTasks(api));
    } catch (e) {
      // Keep the object, not its toString: localizedError maps ApiException
      // by status and a stringified error always falls through to generic.
      if (!mounted) return;
      setState(() {
        error = e;
        loading = false;
      });
    }
  }

  @override
  bool get isOpen => prd != null;

  @override
  Future<bool> stillOpen(ApiClient api) async {
    await api.getPrd(widget.id);
    return true;
  }

  /// The text boxes keep what was typed; [PrdClosed] shows it.
  @override
  void onClosed(ApiException? e) => setState(() {
    error = e;
    prd = null;
  });

  // Fails open: with the role unknown the page keeps offering every legal
  // move, and the server still answers 403 where it must.
  Future<void> _loadRole(ApiClient api, Prd prd) async {
    try {
      final role = (await api.getWorkspace(prd.workspaceId)).myRole;
      if (mounted) setState(() => myRole = role);
      if (prd.projectId == null) return;
      final project = (await api.getProject(prd.projectId!)).project;
      if (mounted) setState(() => planWriter = project.canWritePlan);
    } catch (_) {}
  }

  /// Without them the PRD still reads; its sections name no tasks.
  Future<void> _loadTasks(ApiClient api) async {
    try {
      final linked = await api.listPrdTasks(widget.id);
      if (mounted) setState(() => tasks = linked);
    } catch (_) {}
  }

  @override
  void showPrd(Prd fresh) {
    if (mounted && editors.show(fresh)) setState(() => prd = fresh);
  }

  /// Whoever may change the PRD, by hand or with the coach. The server
  /// decides again on every write.
  @override
  bool get canEdit => prd != null && prd!.access != 'view';

  bool get _canDecide => myRole == null || myRole == 'admin';

  /// The server's rule (api/roadmap_draft.go mayBuildPrd).
  bool get _mayBuild =>
      prd?.projectId == null ? _isAuthor || _canDecide : planWriter ?? canEdit;

  bool get _isAuthor {
    final me = context.read<Session>().user?.id;
    final author = prd?.authorId;
    return me == null || author == null || me == author;
  }

  /// For a button that is gone once it did its work: left to itself, the focus
  /// would fall back to the box used before, which may be the title.
  void _press(VoidCallback act) {
    FocusManager.instance.primaryFocus?.unfocus();
    act();
  }

  /// The author and the workspace's admins move and delete it.
  bool get _keeps => _isAuthor || _canDecide;

  @override
  void onMoved(Prd moved) {
    planWriter = null;
    unawaited(_loadRole(context.read<Session>().api, moved));
  }

  void _openCoach() {
    setState(() => _coachAsked++);
    if (conversation == null) startCoach();
  }

  Future<void> _access() async {
    await showPageAccess(
      context,
      kind: PageKind.prd,
      id: widget.id,
      title: prd!.title,
      workspaceId: prd!.workspaceId,
      hasParent: prd!.projectId != null,
    );
    await refreshPrd();
  }

  @override
  Widget build(BuildContext context) {
    final desk = loading
        ? const BlockLoading()
        : error != null && prd == null
        ? PrdClosed(
            editors: editors,
            gate: pageGate(
              AsyncSnapshot<Object?>.withError(ConnectionState.done, error!),
              _load,
              kind: PageKind.prd,
              id: widget.id,
            ),
          )
        : Stack(
            children: [
              Positioned.fill(child: _prdColumn()),
              Positioned.fill(child: _coachWindow()),
            ],
          );
    return AppScaffold(
      body: desk,
      topBar: prd != null && canEdit
          ? PrdSaveBar(
              editors: editors,
              saving: saving,
              savedOnce: savedOnce,
              onSave: () => _press(saveEdits),
              approved: prd!.status == 'approved',
            )
          : null,
    );
  }

  Widget _coachWindow() {
    final chat = conversation;
    final hasIdea = coachHasIdea(prd!, chat == null ? null : messages);
    return CoachWindow(
      replies: messages.where((m) => m.role != 'user').length + findings,
      asked: _coachAsked,
      startOpen: hasIdea && coachFitsBeside(context),
      nudge: hasIdea || CoachDraft.waits(context, widget.id, messages),
      chatTitle: chat?.title,
      onNewChat: canEdit && chat != null && messages.isNotEmpty
          ? newChat
          : null,
      busy: coachBusy,
      chats: chat == null
          ? null
          : (back) => CoachHistory(
              load: (search) => context.read<Session>().api.listConversations(
                widget.id,
                search: search,
              ),
              openId: chat.id,
              busy: coachBusy,
              onOpen: openChat,
              onRename: renameChat,
              onDelete: deleteChat,
              onBack: back,
            ),
      child: CoachSide(
        conversation: chat,
        messages: messages,
        onPrdDrafted: refreshPrd,
        onMessage: addMessage,
        onMessageDropped: dropMessage,
        onTurnDone: () => Future.wait([refreshPrd(), refreshConversation()]),
        onBeforeSend: saveForCoach,
        onBusy: setCoachBusy,
        onUndoWrite: undoWrite,
        hasIdea: hasIdea,
        onFindings: (n) => mounted ? setState(() => findings = n) : null,
        classic: _classicCoach,
      ),
    );
  }

  Widget _classicCoach() => CoachPanel(
    key: ValueKey(conversation?.id),
    prdId: widget.id,
    conversation: conversation,
    messages: messages,
    onStart: canEdit ? startCoach : null,
    onPrdUpdated: refreshPrd,
    onStageChanged: proposeStage,
    onConfirmStage: confirmStage,
    onDeclineStage: declineStage,
    onTurnDone: refreshConversation,
    onMessage: addMessage,
    onMessageDropped: dropMessage,
    onBeforeSend: saveForCoach,
    onBusy: setCoachBusy,
    onUndoWrite: undoWrite,
  );

  Widget _prdColumn() {
    return PrdDeskColumn(
      prdId: widget.id,
      prd: prd,
      tasks: tasks,
      openAt: widget.section,
      titleCtrl: editors.title,
      sectionCtrls: editors.sections,
      places: places,
      onSaveTitle: () => saveEdits(titleOnly: true),
      onSnapshot: snapshot,
      onBuild: buildRoadmap,
      mayBuild: _mayBuild,
      drafting: drafting,
      canDecide: _canDecide,
      canEdit: canEdit,
      isAuthor: _isAuthor,
      onAccess: prd?.access == 'manage' ? _access : null,
      onMove: _keeps ? movePrd : null,
      onDelete: _keeps ? removePrd : null,
      onCoach: canEdit ? _openCoach : null,
      conflicts: editors.conflicts,
      onUseOther: (key) => _press(() => setState(() => editors.use(key))),
      onKeepMine: (key) => _press(() => setState(() => editors.keep(key))),
      onStatus: setStatus,
      moving: moving,
    );
  }
}
