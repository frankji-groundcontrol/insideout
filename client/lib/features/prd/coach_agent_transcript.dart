import 'package:flutter/material.dart';

import '../../api/models.dart';
import 'coach_chat.dart';
import 'coach_picture_row.dart';
import 'coach_pictures.dart';
import 'coach_transcript.dart';
import 'coach_unanswered.dart';

/// The browser coach's transcript: the introduction until it has said
/// something, and the chosen pictures at the end.
class CoachAgentTranscript extends StatelessWidget {
  const CoachAgentTranscript({
    super.key,
    required this.messages,
    required this.busy,
    required this.pictures,
    required this.seesImages,
    this.onUndoWrite,
    this.onPick,
    this.about = CoachAbout.prd,
    this.hasIdea = false,
    this.intro = true,
  });

  final List<ChatMessage> messages;
  final bool busy;
  final CoachPictures pictures;
  final bool seesImages;
  final Future<void> Function(String writeId)? onUndoWrite;

  /// Sends a suggested first message; null while none can be sent.
  final ValueChanged<String>? onPick;
  final CoachAbout about;

  /// Also without a message: an idea may be a title only.
  final bool hasIdea;

  /// False once the panel itself says that an answer is missing.
  final bool intro;

  @override
  Widget build(BuildContext context) => CoachTranscript(
    messages: messages,
    busy: busy,
    shelf: pictures.shelf,
    onUndoWrite: onUndoWrite,
    tail: [
      if (intro &&
          !busy &&
          messages.every((m) => m.role == 'user') &&
          !lacksAnswer(messages, about))
        CoachIntro(
          onPick: onPick,
          about: about == CoachAbout.prd && (hasIdea || messages.isNotEmpty)
              ? CoachAbout.idea
              : about,
        ),
    ],
    footer: CoachPictureRow(pictures: pictures, seesImages: seesImages),
  );
}
