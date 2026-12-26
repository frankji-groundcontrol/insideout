import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../session/session.dart';
import '../../theme/block_state.dart';
import '../../widgets/guarded_action.dart';
import '../access/ask_access.dart';
import '../access/page_access_dialog.dart';
import 'coach_conversation.dart';
import 'coach_draft.dart';
import 'coach_history.dart';
import 'coach_panel.dart';
import 'coach_side.dart';
import 'coach_unanswered.dart';
import 'coach_window.dart';
import 'prd_build_flow.dart';
import 'prd_desk.dart';
import 'prd_editors.dart';
import 'snapshot_flow.dart';
import 'unsaved_edits.dart';

class PrdPage extends StatefulWidget {
  const PrdPage({super.key, required this.id, this.section});

  final String id;

  /// The section to open at.
  final String? section;

  @override
  State<PrdPage> createState() => _PrdPageState();
}

class _PrdPageState extends State<PrdPage> with CoachConversation<PrdPage> {
  @override
  Future<Conversation?> latestChat(ApiClient api) =>
      api.conversationForPrd(widget.id);

  @override
  Future<Conversation> firstChat(ApiClient api, String locale) =>
      api.startPrdConversation(widget.id, locale);

  @override
  Future<Conversation> anotherChat(ApiClient api, String locale) =>
      api.newConversation(widget.id, locale);

  Prd? prd;
  // The viewer's role in the PRD's workspace; null until it is known.
  String? myRole;
  Object? error;
  bool loading = true;
  List<PrdTask> tasks = const [];
  int findings = 0; // open points of the last review: news for the bubble too
  final editors = PrdEditors();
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
      focus.rememberWorkspace(loaded.workspaceId, notify: true);
      if (loaded.projectId != null) {
        focus.rememberProject(
          loaded.projectId!,
          workspaceId: loaded.workspaceId,
          notify: true,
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
      unawaited(_loadRole(api, loaded.workspaceId));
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

  // Fails open: with the role unknown the status menu keeps offering every
  // legal move, and the server still answers 403 where it must.
  Future<void> _loadRole(ApiClient api, String workspaceId) async {
    try {
      final role = (await api.getWorkspace(workspaceId)).myRole;
      if (mounted) setState(() => myRole = role);
    } catch (_) {}
  }

  /// Without them the PRD still reads; its sections name no tasks.
  Future<void> _loadTasks(ApiClient api) async {
    try {
      final linked = await api.listPrdTasks(widget.id);
      if (mounted) setState(() => tasks = linked);
    } catch (_) {}
  }

  /// Saves what the person changed; without a change there is no request.
  Future<void> _save({bool titleOnly = false}) async {
    final title = editors.editedTitle;
    final edited = !titleOnly && editors.edited.isNotEmpty;
    if (title == null && !edited) return;
    await guardWrite(
      context,
      () => edited
          ? _sendEdits(title: title, seen: {...editors.conflicts})
          : _send(title: title, sections: const {}),
    );
  }

  /// Sends the edited sections, after a look at the stored PRD: one changed
  /// there meanwhile waits for the person's choice instead of being replaced,
  /// unless they have [seen] that version.
  Future<void> _sendEdits({
    String? title,
    Map<String, String> seen = const {},
  }) async {
    showPrd(await context.read<Session>().api.getPrd(widget.id));
    if (!mounted) return;
    final mine = editors.edited
      ..removeWhere((key, _) => editors.conflicts[key] != seen[key]);
    if (title != null || mine.isNotEmpty) {
      await _send(title: title, sections: mine);
    }
  }

  Future<void> _send({
    String? title,
    required Map<String, String> sections,
  }) async {
    editors.sending = sections;
    try {
      showPrd(
        await context.read<Session>().api.updatePrd(
          widget.id,
          title: title,
          sections: sections.isEmpty ? null : sections,
        ),
      );
    } finally {
      editors.sending = const {};
    }
  }

  /// Before a message goes out, so the coach reads what the person wrote.
  /// Sections in conflict stay out of it.
  Future<bool> _saveForCoach() async {
    if (editors.edited.isEmpty && editors.editedTitle == null) return true;
    return guardWrite(context, _sendEdits);
  }

  @override
  void showPrd(Prd fresh) {
    if (mounted && editors.show(fresh)) setState(() => prd = fresh);
  }

  Future<void> _snapshot() => showSnapshotRevision(context, prdId: widget.id);

  Future<void> _build() => buildRoadmapFromPrd(context, widget.id);

  /// Whoever may change the PRD, by hand or with the coach. The server
  /// decides again on every write.
  bool get _canEdit => prd?.access != 'view';

  bool get _isAuthor {
    final me = context.read<Session>().user?.id;
    final author = prd?.authorId;
    return me == null || author == null || me == author;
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
    await _refreshPrd();
  }

  Future<void> _requestReview() async {
    await guardWrite(context, () async {
      final updated = await context.read<Session>().api.updatePrdStatus(
        widget.id,
        'reviewing',
      );
      showPrd(updated);
    });
  }

  @override
  Widget build(BuildContext context) {
    final desk = loading
        ? const BlockLoading()
        : error != null && prd == null
        ? pageGate(
            AsyncSnapshot<Object?>.withError(ConnectionState.done, error!),
            _load,
            kind: PageKind.prd,
            id: widget.id,
          )
        : Stack(
            children: [
              Positioned.fill(child: _prdColumn()),
              Positioned.fill(child: _coachWindow()),
            ],
          );
    return AppScaffold(body: desk);
  }

  /// The coach wrote to the PRD: show it. What the person is still editing
  /// stays, and wins when they save. A failed read is made up for by the next.
  Future<void> _refreshPrd() async {
    try {
      showPrd(await context.read<Session>().api.getPrd(widget.id));
    } catch (_) {}
  }

  Widget _coachWindow() {
    final chat = conversation;
    return CoachWindow(
      replies: messages.where((m) => m.role != 'user').length + findings,
      startOpen: coachStartsOpen(context, prd!, messages),
      nudge: CoachDraft.waits(context, widget.id, messages),
      chatTitle: chat?.title,
      onNewChat: _canEdit && chat != null && messages.isNotEmpty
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
        onPrdDrafted: _refreshPrd,
        onMessage: addMessage,
        onMessageDropped: dropMessage,
        onTurnDone: () => Future.wait([_refreshPrd(), refreshConversation()]),
        onBeforeSend: _saveForCoach,
        onBusy: setCoachBusy,
        onUndoWrite: undoWrite,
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
    onStart: _canEdit ? startCoach : null,
    onPrdUpdated: _refreshPrd,
    onStageChanged: proposeStage,
    onConfirmStage: confirmStage,
    onDeclineStage: declineStage,
    onTurnDone: refreshConversation,
    onMessage: addMessage,
    onMessageDropped: dropMessage,
    onBeforeSend: _saveForCoach,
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
      onSave: _save,
      onSaveTitle: () => _save(titleOnly: true),
      onRequestReview: _requestReview,
      onSnapshot: _snapshot,
      onBuild: _build,
      canDecide: myRole == null || myRole == 'admin',
      canEdit: _canEdit,
      isAuthor: _isAuthor,
      onAccess: prd?.access == 'manage' ? _access : null,
      conflicts: editors.conflicts,
      onUseOther: (key) => setState(() => editors.use(key)),
      onKeepMine: (key) => setState(() => editors.keep(key)),
      onStatus: (status) async {
        await guardWrite(context, () async {
          final updated = await context.read<Session>().api.updatePrdStatus(
            widget.id,
            status,
          );
          showPrd(updated);
        });
      },
    );
  }
}
