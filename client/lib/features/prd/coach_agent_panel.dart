import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../api/models.dart';
import '../../coach_agent/agent_messages.dart';
import '../../coach_agent/agent_worker.dart';
import '../../coach_agent/picture_input.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import 'coach_agent_transcript.dart';
import 'coach_chat.dart';
import 'coach_draft.dart';
import 'coach_live_reply.dart';
import 'coach_panel_layout.dart';
import 'coach_phase.dart';
import 'coach_pictures.dart';
import 'coach_review.dart';
import 'coach_side.dart';
import 'coach_unanswered.dart';

/// The coach as an agent that runs in this browser
/// (docs/plans/2026-12-24-coach-browser-agent.md). The worker thinks, reads and
/// drafts; this panel shows it and hands it a short-lived token when it asks.
class CoachAgentPanel extends StatefulWidget {
  const CoachAgentPanel({
    super.key,
    required this.openWorker,
    required this.conversation,
    required this.side,
  });

  final OpenAgentWorker openWorker;
  final Conversation conversation;

  /// The rest of what the page gives its coach.
  final CoachSide side;

  @override
  State<CoachAgentPanel> createState() => _CoachAgentPanelState();
}

class _CoachAgentPanelState extends State<CoachAgentPanel>
    with CoachBackoff<CoachAgentPanel> {
  late final pictures = CoachPictures(
    PictureShelf(context.read<Session>().api, widget.conversation.id),
  );
  late final PictureInput? input = widget.side.openPictures?.call(
    accepts: ([at]) => mounted && coachTakes(context, at),
    onPictures: pictures.add,
  );
  late final draft = CoachDraft(
    userId: context.read<Session>().user?.id,
    about: widget.conversation.aboutId,
    messages: widget.side.messages,
    pictures: pictures..addListener(() => setState(() {})),
  );

  /// Of the PRD; a plan has none.
  late final CoachReview? review = widget.conversation.aboutPlan
      ? null
      : CoachReview.of(context, widget.conversation.prdId);
  AgentWorker? worker;
  CoachPhase phase = CoachPhase.loading;
  final reply = LiveReply();
  Object? error;

  // The message under way, from the tap on Send until its turn ends.
  ChatMessage? sent;
  bool stoppable = false; // the worker has it
  bool resent = false; // this tab was out of date and has started over
  bool replied = false;
  String? cut; // why the last answer ended early, as a text key
  bool asked = false; // what the page opened the coach with

  @override
  void initState() {
    super.initState();
    draft; // reads what was typed before
    input; // listens for paste and drop
    review
      ?..addListener(() => widget.side.onFindings?.call(review!.open.length))
      ..load();
    _load();
  }

  @override
  void dispose() {
    worker?.close();
    input?.close();
    draft.dispose();
    review?.dispose();
    super.dispose();
  }

  void _load() {
    worker?.close();
    late final AgentWorker opened;
    // A closed worker may still have a message on its way.
    bool current() => mounted && identical(worker, opened);
    opened = widget.openWorker(
      onMessage: (m) => current() ? _onMessage(m) : null,
      onBroken: () => current() ? unawaited(_onBroken()) : null,
    );
    worker = opened;
    phase = CoachPhase.loading;
    reply.clear();
    opened.send(
      agentInit(
        context.read<Session>().api,
        widget.conversation,
        context.read<Appearance>().locale,
        rootId: widget.side.plan?.rootId,
        mine: widget.side.plan?.mine,
      ),
    );
  }

  void _reload() => setState(() {
    error = null;
    _load();
  });

  /// The worker crashed. The message may have been stored before that, so the
  /// transcript is read again before the text goes back to the composer.
  Future<void> _onBroken() async {
    final message = sent;
    setState(() {
      phase = CoachPhase.broken;
      sent = null;
      reply.clear();
    });
    if (message == null) return;
    widget.side.onMessageDropped(message);
    await widget.side.onTurnDone();
    await WidgetsBinding.instance.endOfFrame; // which brings the new messages
    if (!mounted) return;
    isLastQuestion(widget.side.messages, message.content, message.images)
        ? cut = 'coach.unanswered'
        : draft.giveBack();
    draft.settle();
    _rest();
  }

  void _onMessage(Map<String, dynamic> m) {
    switch (m['type']) {
      case 'token':
        unawaited(sendAgentToken(context.read<Session>().api, worker));
      case 'ready':
        // A message still under way waited for this fresh start.
        sent == null ? setState(() => phase = CoachPhase.idle) : _prompt();
        if (!asked && sent == null) {
          asked = true;
          if (widget.side.plan?.ask case final ask?) unawaited(_send(ask));
        }
      case 'delta' || 'source' || 'activity' || 'drafted':
        setState(() => reply.add(m));
        if (m['type'] == 'drafted') unawaited(widget.side.onPrdDrafted());
      case 'message':
        setState(() => reply.add(m));
        replied = true;
        _keepReply();
      case 'proposed':
        widget.side.plan?.onProposed();
      case 'review':
        review?.hear(m);
      case 'done':
        if (replied) announceReply(context);
        if (m['stopped'] == true) cut = 'coach.stopped';
        unawaited(_finish(answered: replied));
      case 'failed':
        _onFailed(m);
    }
  }

  void _onFailed(Map<String, dynamic> m) {
    final message = sent;
    final undone = m['undone'] == true;
    final reload = m['reload'] == true;
    if (undone && reload && message != null && !resent) {
      unawaited(_startOver(message));
      return;
    }
    final failure = agentFailure(m);
    if (m['code'] != 'stopped') setState(() => error = failure);
    if (phase == CoachPhase.loading) {
      setState(() => phase = CoachPhase.broken);
      _takeBack();
      _rest();
      return;
    }
    if (failure is ApiException && isCoachBackoff(failure)) {
      startRetry(coachRetrySeconds(failure));
    }
    undone ? _takeBack() : cut = 'coach.unanswered';
    if (reload) setState(_load);
    unawaited(_finish());
  }

  /// This tab was out of date: loads the chat again. The worker's "ready" then
  /// sends [message] once more.
  Future<void> _startOver(ChatMessage message) async {
    setState(() {
      resent = true;
      phase = CoachPhase.loading;
      reply.clear();
    });
    widget.side.onMessageDropped(message);
    await widget.side.onTurnDone();
    if (!mounted || !identical(sent, message)) return;
    widget.side.onMessage(message); // after what the other tab said
    setState(_load);
  }

  /// A refused message returns to the composer.
  void _takeBack() {
    final message = sent;
    if (message == null) return;
    widget.side.onMessageDropped(message);
    draft.giveBack();
    setState(() {
      sent = null;
      reply.clear();
    });
  }

  /// Moves the reply from the live buffer into the page's transcript.
  void _keepReply() {
    if (reply.isEmpty) return;
    widget.side.onMessage(reply.message);
    setState(reply.clear);
  }

  Future<void> _finish({bool answered = false}) async {
    _keepReply();
    draft.settle();
    sent = null;
    await review?.settle(done: answered);
    await widget.side.onTurnDone();
    _rest();
  }

  /// The turn is over, unless the next message is already on its way.
  void _rest() {
    if (!mounted || sent != null) return;
    review?.fixing = null;
    setState(() {
      reply.clear();
      if (phase == CoachPhase.working) phase = CoachPhase.idle;
    });
    widget.side.onBusy?.call(false);
  }

  /// Sends the box's text and pictures, or [preset]: a suggestion, which leaves
  /// both alone.
  Future<void> _send([String? preset]) async {
    final text = (preset ?? draft.box.text).trim();
    final images = preset == null ? pictures.images : const <MessageImage>[];
    if ((text.isEmpty && images.isEmpty) || !_canSend) return;
    if (preset == null) draft.take();
    final message = ChatMessage(
      id: '',
      role: 'user',
      content: text,
      images: images,
    );
    setState(() {
      phase = CoachPhase.working;
      error = cut = null;
      sent = message;
      stoppable = resent = replied = false;
    });
    widget.side.onBusy?.call(true);
    widget.side.onMessage(message);
    final go = await widget.side.onBeforeSend?.call() ?? true;
    // The worker may have broken down meanwhile, or the panel gone.
    if (!mounted || !identical(sent, message)) return;
    if (go) return _prompt();
    _takeBack();
    _rest();
  }

  void _prompt() {
    setState(() {
      phase = CoachPhase.working;
      stoppable = true;
    });
    worker!.send(agentPrompt(sent!));
  }

  void _stop() {
    review?.fixing = null; // half a reply mends nothing
    worker?.send({'type': 'stop'});
  }

  bool get _canSend =>
      phase == CoachPhase.idle &&
      retry == 0 &&
      !draft.isSending &&
      pictures.ready;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final plan = widget.side.plan;
    return CoachPanelLayout(
      transcript: CoachAgentTranscript(
        messages: [...widget.side.messages, if (!reply.isEmpty) reply.message],
        busy: sent != null || phase == CoachPhase.working,
        pictures: pictures,
        seesImages: widget.conversation.seesImages,
        onUndoWrite: widget.side.onUndoWrite,
        onPick: _canSend ? _send : null,
        about: widget.side.about,
        hasIdea: widget.side.hasIdea,
        intro: cut == null,
      ),
      below: (maxText) => [
        CoachNotices(error: error, retry: retry),
        if (review case final review?)
          CoachReviewCard(
            review: review,
            maxHeight: maxText,
            onFix: _canSend ? _send : null,
          ),
        if (plan != null) plan.card(maxText, _canSend ? _send : null),
        if (phase == CoachPhase.idle && sent == null)
          CoachUnanswered(
            side: widget.side,
            cut: cut,
            unsent: draft.restored,
            onSend: _canSend ? _send : null,
          ),
        CoachPhaseLine(
          phase: phase,
          doing: reply.doing(t),
          onReload: _reload,
          onStop: stoppable ? _stop : null,
        ),
        CoachComposerBar(
          controller: draft.box,
          onSend: _canSend ? _send : null,
          onAttach: input?.pick,
        ),
      ],
    );
  }
}
