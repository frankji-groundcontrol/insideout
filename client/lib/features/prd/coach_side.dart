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
import 'coach_chat.dart';
import 'coach_plan_side.dart';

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
    this.hasIdea = false,
    this.plan,
    this.openWorker = platformWorker,
    this.openPictures = pictures.openPictureInput,
  });

  /// What runs the agent on this device; null where nothing can.
  static const OpenAgentWorker? platformWorker = platform.openAgentWorker;

  final Widget Function() classic;
  final Conversation? conversation;
  final List<ChatMessage> messages;
  final Future<void> Function() onPrdDrafted;

  /// The page's transcript: a message joins it, a refused one leaves it again,
  /// and [onTurnDone] re-reads the stored ones.
  final void Function(ChatMessage message) onMessage;
  final void Function(ChatMessage message) onMessageDropped;
  final Future<void> Function() onTurnDone;

  final Future<bool> Function()? onBeforeSend;
  final ValueChanged<bool>? onBusy;
  final Future<void> Function(String writeId)? onUndoWrite;
  final ValueChanged<int>? onFindings;

  /// The PRD is still the idea it was made from.
  final bool hasIdea;

  /// Set where the coach works on a project's plan instead of a PRD.
  final PlanSide? plan;

  CoachAbout get about => plan?.about ?? CoachAbout.prd;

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
      conversation: conversation,
      side: this,
    );
  }
}
