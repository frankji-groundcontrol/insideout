import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../coach_agent/draft_store_stub.dart'
    if (dart.library.ui_web) '../../coach_agent/draft_store_web.dart';
import '../../session/session.dart';
import 'coach_pictures.dart';

/// Whether [text] is the last thing the person said in [messages]. A picture is
/// sent only once, so the first of [images] tells for sure.
bool isLastQuestion(
  List<ChatMessage> messages,
  String text, [
  List<MessageImage> images = const [],
]) {
  final last = messages.lastIndexWhere((m) => m.role == 'user');
  if (last < 0) return false;
  if (images.isNotEmpty) {
    return messages[last].images.any((i) => i.id == images.first.id);
  }
  return messages[last].content.trim() == text.trim();
}

/// What the person has for the coach: the text and pictures beside the box, and
/// those being sent. Both texts survive a reload and a switch of chat. They are kept per person
/// and what the chat is about ([about], an id), so another account in the same tab never sees them. Pictures last as
/// long as the panel.
class CoachDraft {
  CoachDraft({
    required String? userId,
    required String about,
    required List<ChatMessage> messages,
    this.pictures,
  }) : _key = userId == null ? null : 'coach.$userId.$about' {
    final unsent = _read('sending');
    if (unsent != null && !isLastQuestion(messages, unsent)) {
      restored = true;
      box.text = _join(unsent, _read('text') ?? '');
      _write('text', box.text);
    } else {
      box.text = _read('text') ?? '';
    }
    _write('sending', null);
    box.addListener(() => _write('text', box.text.isEmpty ? null : box.text));
  }

  /// Whether a message waits here that was on its way when the page closed.
  static bool waits(
    BuildContext context,
    String about,
    List<ChatMessage> messages,
  ) {
    final userId = context.read<Session>().user?.id;
    final unsent = userId == null
        ? null
        : readDraft('coach.$userId.$about.sending');
    return unsent != null && !isLastQuestion(messages, unsent);
  }

  final box = TextEditingController();

  /// Such a message is back in the box, until the next one goes out.
  bool restored = false;

  /// Null where none can be sent.
  final CoachPictures? pictures;

  /// Null when nobody is signed in: nothing is kept then.
  final String? _key;
  String? _sending;

  bool get isSending => _sending != null;

  /// Empties the box: what was in it is on its way.
  void take() {
    restored = false;
    final text = box.text.trim();
    _sending = text;
    _write('sending', text.isEmpty ? null : text);
    box.clear();
    pictures?.take();
  }

  /// The message arrived.
  void settle() {
    _sending = null;
    _write('sending', null);
    pictures?.settle();
  }

  /// The message was refused: it goes in front of what was added since.
  void giveBack() {
    final unsent = _sending;
    if (unsent == null) return;
    final text = _join(unsent, box.text);
    box.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    pictures?.giveBack();
    settle();
  }

  void dispose() {
    box.dispose();
    pictures?.dispose();
  }

  static String _join(String first, String second) =>
      [first, second].where((text) => text.isNotEmpty).join('\n\n');

  String? _read(String what) => _key == null ? null : readDraft('$_key.$what');

  void _write(String what, String? text) {
    if (_key != null) writeDraft('$_key.$what', text);
  }
}
