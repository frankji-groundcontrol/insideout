import 'package:flutter/material.dart';

import '../../api/models.dart';
import 'coach_chat.dart';
import 'coach_picture_row.dart';
import 'coach_pictures.dart';
import 'coach_transcript.dart';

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
  });

  final List<ChatMessage> messages;
  final bool busy;
  final CoachPictures pictures;
  final bool seesImages;
  final Future<void> Function(String writeId)? onUndoWrite;

  /// Sends a suggested first message; null while none can be sent.
  final ValueChanged<String>? onPick;
  final CoachAbout about;

  @override
  Widget build(BuildContext context) => CoachTranscript(
    messages: messages,
    busy: busy,
    shelf: pictures.shelf,
    onUndoWrite: onUndoWrite,
    tail: [
      if (!busy && messages.every((m) => m.role == 'user'))
        CoachIntro(onPick: onPick, about: about),
    ],
    footer: CoachPictureRow(pictures: pictures, seesImages: seesImages),
  );
}
