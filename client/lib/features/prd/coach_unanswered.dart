import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import 'coach_chat.dart';
import 'coach_side.dart';
import 'coach_window.dart';

/// Whether the last message of a chat still waits for its answer. The idea a
/// PRD was made from stands alone as its first one, and the introduction takes
/// it up.
bool lacksAnswer(List<ChatMessage> messages, CoachAbout about) =>
    messages.lastOrNull?.role == 'user' &&
    (messages.length > 1 || about != CoachAbout.prd);

/// Whether the coach waits to take up a PRD that is still an idea nobody has
/// worked on. [chat] holds what was written under the idea's title, if anything;
/// it is null for someone who has none here.
bool coachHasIdea(Prd prd, List<ChatMessage>? chat) =>
    chat != null &&
    prd.access != 'view' &&
    chat.every((m) => m.role == 'user') &&
    prd.sections.values.every((text) => text.trim().isEmpty);

/// Whether the coach's window fits beside the page's column and covers none of
/// it: only then does it open by itself.
bool coachFitsBeside(BuildContext context) =>
    (MediaQuery.sizeOf(context).width - Cobalt.contentMaxWidth) / 2 >=
    CoachWindow.width + Cobalt.space6;

/// Above the composer once the last message got no full answer, or was not even
/// sent.
class CoachUnanswered extends StatelessWidget {
  const CoachUnanswered({
    super.key,
    required this.side,
    required this.cut,
    required this.unsent,
    required this.onSend,
  });

  final CoachSide side;

  /// Why the last answer ended early, as a text key; null when it did not.
  final String? cut;

  /// A message that a reload held up is back in the composer.
  final bool unsent;

  /// Null while nothing can be sent.
  final ValueChanged<String>? onSend;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    if (unsent) return CoachLine(t('coach.unsent'));
    if (cut == null && !lacksAnswer(side.messages, side.about)) {
      return const SizedBox.shrink();
    }
    final last = side.messages.lastWhere((m) => m.role == 'user').content;
    // A picture is sent only once, so a message without text is asked about.
    final text = last.trim().isEmpty ? t('coach.answerThat') : last;
    return CoachLine(
      t(cut ?? 'coach.unanswered'),
      label: t('coach.sendAgain'),
      onTap: onSend == null ? null : () => onSend!(text),
    );
  }
}
