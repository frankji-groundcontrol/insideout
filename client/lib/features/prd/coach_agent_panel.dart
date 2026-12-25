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
import 'coach_chat.dart';
import 'coach_draft.dart';
import 'coach_live_reply.dart';
import 'coach_picture_row.dart';
import 'coach_phase.dart';
import 'coach_pictures.dart';
import 'coach_review.dart';
import 'coach_transcript.dart';

/// The coach as an agent that runs in this browser
/// (docs/plans/2026-12-24-coach-browser-agent.md). The worker thinks, reads and
/// drafts; this panel shows it and hands it a short-lived token when it asks.
class CoachAgentPanel extends StatefulWidget {
  const CoachAgentPanel({
    super.key,
    required this.openWorker,
    required this.conversation,
    required this.messages,
    required this.onPrdDrafted,
    required this.onMessage,
    required this.onMessageDropped,
    required this.onTurnDone,
    this.onBeforeSend,
    this.onBusy,
    this.onUndoWrite,
    this.openPictures,
  });

  final OpenAgentWorker openWorker;
  final Conversation conversation;
  final List<ChatMessage> messages;
  final Future<void> Function() onPrdDrafted;

  /// The page's transcript: a message joins it, a refused one leaves it again,
  /// and [onTurnDone] re-reads the stored ones.
  final void Function(ChatMessage message) onMessage;
  final void Function(ChatMessage message) onMessageDropped;
  final Future<void> Function() onTurnDone;

  /// Runs before a message is sent; false keeps the text and sends nothing.
  final Future<bool> Function()? onBeforeSend;

  /// True when a send starts, false once the panel is idle again.
  final ValueChanged<bool>? onBusy;

  /// Undoes one section the coach wrote.
  final Future<void> Function(String writeId)? onUndoWrite;

  /// Null where no picture can be chosen.
  final OpenPictureInput? openPictures;

  @override
  State<CoachAgentPanel> createState() => _CoachAgentPanelState();
}

class _CoachAgentPanelState extends State<CoachAgentPanel>
    with CoachBackoff<CoachAgentPanel> {
  late final pictures = CoachPictures(
    PictureShelf(context.read<Session>().api, widget.conversation.id),
  );
  late final PictureInput? input = widget.openPictures?.call(
    accepts: ([at]) => mounted && coachTakes(context, at),
    onPictures: pictures.add,
  );
  late final draft = CoachDraft(
    userId: context.read<Session>().user?.id,
    prdId: widget.conversation.prdId,
    messages: widget.messages,
    pictures: pictures..addListener(() => setState(() {})),
  );
  late final review = CoachReview.of(context, widget.conversation.prdId);
  AgentWorker? worker;
  CoachPhase phase = CoachPhase.loading;
  final reply = LiveReply();
  Object? error;

  // The message under way, from the tap on Send until its turn ends.
  ChatMessage? sent;
  bool stoppable = false; // the worker has it
  bool resent = false; // this tab was out of date and has started over
  bool replied = false;

  @override
  void initState() {
    super.initState();
    draft; // reads what was typed before
    input; // listens for paste and drop
    review.load();
    _load();
  }

  @override
  void dispose() {
    worker?.close();
    input?.close();
    draft.dispose();
    review.dispose();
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
    widget.onMessageDropped(message);
    await widget.onTurnDone();
    await WidgetsBinding.instance.endOfFrame; // which brings the new messages
    if (!mounted) return;
    isLastQuestion(widget.messages, message.content, message.images)
        ? draft.settle()
        : draft.giveBack();
    _rest();
  }

  void _onMessage(Map<String, dynamic> m) {
    switch (m['type']) {
      case 'token':
        unawaited(sendAgentToken(context.read<Session>().api, worker));
      case 'ready':
        // A message still under way waited for this fresh start.
        sent == null ? setState(() => phase = CoachPhase.idle) : _prompt();
      case 'delta' || 'source' || 'activity':
        setState(() => reply.add(m));
      case 'message':
        setState(() => reply.add(m));
        replied = true;
        _keepReply();
      case 'drafted':
        unawaited(widget.onPrdDrafted());
      case 'review':
        review.load();
      case 'done':
        if (replied) announceReply(context);
        unawaited(_finish());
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
    final status = m['status'] as int?;
    final failure = status == 0
        ? TimeoutException('coach')
        : toApiError(status, m);
    if (m['code'] != 'stopped') setState(() => error = failure);
    if (phase == CoachPhase.loading) {
      setState(() => phase = CoachPhase.broken);
      if (message == null) return;
      _takeBack();
      _rest();
      return;
    }
    if (failure is ApiException && isCoachBackoff(failure)) {
      startRetry(coachRetrySeconds(failure));
    }
    if (undone) _takeBack();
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
    widget.onMessageDropped(message);
    await widget.onTurnDone();
    if (!mounted || !identical(sent, message)) return;
    widget.onMessage(message); // after what the other tab said
    setState(_load);
  }

  /// A refused message returns to the composer.
  void _takeBack() {
    final message = sent;
    if (message == null) return;
    widget.onMessageDropped(message);
    draft.giveBack();
    setState(() {
      sent = null;
      reply.clear();
    });
  }

  /// Moves the reply from the live buffer into the page's transcript.
  void _keepReply() {
    if (reply.isEmpty) return;
    widget.onMessage(reply.message);
    setState(reply.clear);
  }

  Future<void> _finish() async {
    _keepReply();
    draft.settle();
    sent = null;
    review.load(); // a changed section may settle a finding
    await widget.onTurnDone();
    _rest();
  }

  /// The turn is over, unless the next message is already on its way.
  void _rest() {
    if (!mounted || sent != null) return;
    setState(() {
      reply.clear();
      if (phase == CoachPhase.working) phase = CoachPhase.idle;
    });
    widget.onBusy?.call(false);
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
      error = null;
      sent = message;
      stoppable = resent = replied = false;
    });
    widget.onBusy?.call(true);
    widget.onMessage(message);
    final go = await widget.onBeforeSend?.call() ?? true;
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

  bool get _canSend =>
      phase == CoachPhase.idle &&
      retry == 0 &&
      !draft.isSending &&
      pictures.ready;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final shown = [...widget.messages, if (!reply.isEmpty) reply.message];
    return Listener(
      behavior:
          HitTestBehavior.opaque, // a picture may be dropped anywhere on it
      child: Column(
        children: [
          Expanded(
            child: CoachTranscript(
              messages: shown,
              busy: sent != null || phase == CoachPhase.working,
              shelf: pictures.shelf,
              onUndoWrite: widget.onUndoWrite,
              tail: [
                if (shown.every((m) => m.role == 'user'))
                  CoachIntro(onPick: _canSend ? _send : null),
              ],
              footer: CoachPictureRow(
                pictures: pictures,
                seesImages: widget.conversation.seesImages,
              ),
            ),
          ),
          CoachNotices(error: error, retry: retry),
          CoachReviewCard(review: review, onFix: _canSend ? _send : null),
          CoachPhaseLine(
            phase: phase,
            doing: reply.doing(t),
            onReload: _reload,
            onStop: stoppable ? () => worker?.send({'type': 'stop'}) : null,
          ),
          CoachComposerBar(
            controller: draft.box,
            onSend: _canSend ? _send : null,
            onAttach: input?.pick,
          ),
        ],
      ),
    );
  }
}
