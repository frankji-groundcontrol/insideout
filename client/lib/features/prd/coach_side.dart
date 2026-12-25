import 'package:flutter/material.dart';

import '../../api/models.dart';
import '../../coach_agent/agent_platform_stub.dart'
    if (dart.library.ui_web) '../../coach_agent/agent_platform_web.dart'
    as platform;
import '../../coach_agent/agent_worker.dart';
import '../../coach_agent/picture_input.dart';
import '../../coach_agent/picture_input_stub.dart'
    if (dart.library.ui_web) '../../coach_agent/picture_input_web.dart'
    as pictures;
import 'coach_agent_panel.dart';

/// The coach that fits the device: the agent where a browser can run it, the
/// server's ([classic]) in the mobile apps and before there is a conversation.
class CoachSide extends StatelessWidget {
  const CoachSide({
    super.key,
    required this.classic,
    required this.conversation,
    required this.messages,
    required this.onPrdDrafted,
    required this.onMessage,
    required this.onMessageDropped,
    required this.onTurnDone,
    this.onBeforeSend,
    this.onBusy,
    this.onUndoWrite,
    this.onFindings,
    this.openWorker = platform.openAgentWorker,
    this.openPictures = pictures.openPictureInput,
  });

  final Widget Function() classic;
  final Conversation? conversation;
  final List<ChatMessage> messages;
  final Future<void> Function() onPrdDrafted;
  final void Function(ChatMessage message) onMessage;
  final void Function(ChatMessage message) onMessageDropped;
  final Future<void> Function() onTurnDone;

  final Future<bool> Function()? onBeforeSend;
  final ValueChanged<bool>? onBusy;
  final Future<void> Function(String writeId)? onUndoWrite;
  final ValueChanged<int>? onFindings;

  /// Null where no agent can run.
  final OpenAgentWorker? openWorker;

  /// Null where no picture can be chosen.
  final OpenPictureInput? openPictures;

  @override
  Widget build(BuildContext context) {
    final open = openWorker;
    final conversation = this.conversation;
    if (open == null || conversation == null) return classic();
    return CoachAgentPanel(
      key: ValueKey(conversation.id),
      openWorker: open,
      openPictures: openPictures,
      conversation: conversation,
      messages: messages,
      onPrdDrafted: onPrdDrafted,
      onMessage: onMessage,
      onMessageDropped: onMessageDropped,
      onTurnDone: onTurnDone,
      onBeforeSend: onBeforeSend,
      onBusy: onBusy,
      onUndoWrite: onUndoWrite,
      onFindings: onFindings,
    );
  }
}
