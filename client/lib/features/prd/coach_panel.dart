import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../api/models.dart';
import '../../api/sse.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import 'coach_chat.dart';
import 'coach_column.dart';
import 'coach_draft.dart';
import 'coach_finding.dart';
import 'coach_pictures.dart';
import 'coach_start.dart';
import 'coach_suggestions.dart';
import 'coach_transcript.dart';
import 'coach_trust_notices.dart';
import 'coach_trust_row.dart';

class CoachPanel extends StatefulWidget {
  const CoachPanel({
    super.key,
    required this.prdId,
    required this.conversation,
    required this.messages,
    required this.onPrdUpdated,
    required this.onStageChanged,
    this.onStart,
    this.onConfirmStage,
    this.onDeclineStage,
    this.onTurnDone,
    this.onMessage,
    this.onMessageDropped,
    this.onBeforeSend,
    this.onBusy,
    this.onUndoWrite,
  });

  final String prdId;
  final Conversation? conversation;
  final List<ChatMessage> messages;
  final Future<void> Function() onPrdUpdated;
  final void Function(String stage) onStageChanged;

  /// Starts the viewer's own conversation; null when they may not.
  final Future<void> Function()? onStart;

  /// Confirm / decline the coach's pending stage proposal; the page owns
  /// the conversation state both move.
  final Future<void> Function()? onConfirmStage;
  final VoidCallback? onDeclineStage;

  /// Runs when a turn ends, however it ended: the page refreshes the stored
  /// conversation the proposal's trust notes come from.
  final Future<void> Function()? onTurnDone;

  /// Adds a message to the page's transcript: the sent text at once, the
  /// streamed reply when the turn ends (rv5-FE-01); [onTurnDone] then re-reads
  /// the stored ones.
  final void Function(ChatMessage message)? onMessage;

  /// Takes back a sent message [onMessage] added when the send failed: its
  /// text returns to the composer, and a re-read shows it if it was stored.
  final void Function(ChatMessage message)? onMessageDropped;

  /// Runs before a message is sent; false keeps the text and sends nothing.
  final Future<bool> Function()? onBeforeSend;

  /// True when a send starts, false once the panel is idle again.
  final ValueChanged<bool>? onBusy;

  /// Undoes one section the coach wrote.
  final Future<void> Function(String writeId)? onUndoWrite;

  @override
  State<CoachPanel> createState() => _CoachPanelState();
}

class _CoachPanelState extends State<CoachPanel> with CoachBackoff<CoachPanel> {
  late final draft = CoachDraft(
    userId: context.read<Session>().user?.id,
    prdId: widget.prdId,
    messages: widget.messages,
  );
  // Read only once there is a conversation; the page gives each its own panel.
  late final shelf = PictureShelf(
    context.read<Session>().api,
    widget.conversation!.id,
  );
  String stream = '';
  Object? error;
  bool sending = false;
  List<Map<String, dynamic>> findings = const [];
  // The turn's message_start reported the template (offline) streamer; each
  // turn re-reports, so a later real streamer clears it again.
  bool coachOffline = false;
  // Completes when the panel is gone, so a turn still streaming has its
  // connection (and the model call behind it) closed with it. Closing the
  // window is not leaving it: that reply keeps coming.
  final gone = Completer<void>();

  @override
  void initState() {
    super.initState();
    draft; // reads what was typed before
  }

  @override
  void dispose() {
    gone.complete();
    draft.dispose();
    super.dispose();
  }

  /// Sends the box's text, or [preset]: a suggestion, which leaves the box alone.
  Future<void> _send([String? preset]) async {
    final conv = widget.conversation;
    final text = (preset ?? draft.box.text).trim();
    if (conv == null || text.isEmpty || _busy) return;
    if (preset == null) draft.take();
    setState(() {
      sending = true;
      stream = '';
      error = null;
    });
    widget.onBusy?.call(true);
    final sent = ChatMessage(id: '', role: 'user', content: text);
    widget.onMessage?.call(sent);
    final go = await widget.onBeforeSend?.call() ?? true;
    if (!mounted) return;
    final delivered = go && await _deliver(conv.id, text);
    if (!mounted) return;
    if (delivered) {
      draft.settle();
    } else {
      draft.giveBack();
      widget.onMessageDropped?.call(sent);
    }
    // The reply joins the transcript before the buffer empties, so it stays on
    // screen even when the re-read below fails.
    final reply = stream;
    if (reply.isNotEmpty) {
      widget.onMessage?.call(
        ChatMessage(id: '', role: 'assistant', content: reply),
      );
      if (delivered) announceReply(context);
    }
    setState(() => stream = '');
    // Refresh before the confirm button frees up (see CoachProposalRow).
    if (go) await widget.onTurnDone?.call();
    if (!mounted) return;
    setState(() => sending = false);
    widget.onBusy?.call(false);
  }

  /// One turn with the server; false when it failed, which [error] then shows.
  Future<bool> _deliver(String conversationId, String text) async {
    try {
      await context.read<Session>().api.sendCoach(
        conversationId,
        text,
        _handlers(),
        stop: gone.future,
      );
      return true;
    } catch (e) {
      // The panel may have left the screen while the send was in flight.
      if (!mounted) return false;
      // The object, not its text: localizedError maps its status or type (the
      // stream's idle TimeoutException to error.network), and the countdown
      // copy reads the same fields.
      setState(() => error = e);
      if (e is ApiException && isCoachBackoff(e)) {
        startRetry(coachRetrySeconds(e));
      }
      return false;
    }
  }

  CoachHandlers _handlers() => CoachHandlers(
    onMessageStart: (offline) {
      if (mounted) setState(() => coachOffline = offline);
    },
    onDelta: (chunk) {
      if (mounted) setState(() => stream += chunk);
    },
    onPrdUpdated: (_) => widget.onPrdUpdated(),
    onStageChanged: (stage) {
      // Findings belong to the stage they were raised in.
      if (mounted) setState(() => findings = const []);
      widget.onStageChanged(stage);
    },
    onFactRecorded: (fact) {
      if (mounted) noticeFactRecorded(context, fact);
    },
    onCriticFindings: (next) {
      if (mounted) setState(() => findings = next);
    },
    onCriticSkipped: (reason, rounds) {
      if (mounted) noticeCriticSkipped(context, reason, rounds);
    },
  );

  bool get _busy => sending || retry > 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final stage = widget.conversation?.stage ?? 'clarify';
    final suggestions = l10n.suggestions(stage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.conversation != null) CoachStage(stage: stage),
        // The stream disclosed the offline streamer: say so before the
        // member mistakes canned echoes for coaching.
        if (coachOffline)
          Padding(
            padding: const EdgeInsets.only(bottom: Cobalt.space3),
            child: BlockBanner(
              message: l10n.t('coach.offline'),
              tone: BlockTone.info,
            ),
          ),
        // The proposal rides under the masthead: the header keeps the
        // confirmed stage, this row hands the member the decision.
        if (widget.conversation?.pendingStage != null &&
            widget.onConfirmStage != null)
          CoachProposalRow(
            conversation: widget.conversation!,
            busy: sending,
            onConfirm: widget.onConfirmStage!,
            onDecline: widget.onDeclineStage ?? () {},
          ),
        if (widget.conversation == null)
          CoachStart(
            message: l10n.t(
              widget.onStart == null
                  ? 'coach.notAllowed'
                  : 'coach.noConversation',
            ),
            onStart: widget.onStart,
          )
        else ...[
          if (suggestions.isNotEmpty)
            CoachSuggestions(
              suggestions: suggestions,
              onPick: _busy ? null : _send,
            ),
          Expanded(
            child: CoachTranscript(
              messages: [
                ...widget.messages,
                if (stream.isNotEmpty)
                  ChatMessage(id: '', role: 'assistant', content: stream),
              ],
              busy: sending,
              shelf: shelf,
              onUndoWrite: widget.onUndoWrite,
              tail: [
                for (final finding in findings)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Cobalt.space6,
                    ),
                    child: CoachFinding(finding: finding),
                  ),
              ],
            ),
          ),
        ],
        CoachNotices(error: error, retry: retry),
        if (sending) CoachLine(l10n.t('coach.thinking')),
        if (widget.conversation != null)
          CoachComposerBar(controller: draft.box, onSend: _busy ? null : _send),
      ],
    );
  }
}
