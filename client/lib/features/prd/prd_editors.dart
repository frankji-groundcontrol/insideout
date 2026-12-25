import 'package:flutter/widgets.dart';

import '../../api/models.dart';

/// The PRD page's text boxes, told apart from the stored PRD they show: a box
/// the person has not touched follows what is stored, one they are editing is
/// left alone, and only edited sections are sent on a save.
class PrdEditors {
  final title = TextEditingController();
  final sections = {
    for (final key in prdSectionKeys) key: TextEditingController(),
  };
  Prd? _shown;

  /// The stored text of each section that changed while the person was editing
  /// it, until they choose.
  final conflicts = <String, String>{};

  /// The sections a save is sending now: their return is no one else's change.
  Map<String, String> sending = const {};

  /// Shows [fresh]. False when it is older than what is shown: two reads can
  /// answer out of order.
  bool show(Prd fresh) {
    final old = _shown;
    if (old != null &&
        DateTime.parse(
          fresh.updatedAt,
        ).isBefore(DateTime.parse(old.updatedAt))) {
      return false;
    }
    _follow(title, old?.title, fresh.title);
    sections.forEach((key, box) {
      final was = old?.sections[key] ?? '';
      final now = fresh.sections[key] ?? '';
      _follow(box, was, now);
      if (box.text == now || sending[key] == now) {
        conflicts.remove(key);
      } else if (now != was) {
        conflicts[key] = now;
      }
    });
    _shown = fresh;
    return true;
  }

  void _follow(TextEditingController box, String? old, String? fresh) {
    final text = fresh ?? '';
    if (box.text == (old ?? '') && box.text != text) box.text = text;
  }

  /// Takes the stored text in place of the person's.
  void use(String key) {
    final stored = conflicts.remove(key);
    if (stored != null) sections[key]!.text = stored;
  }

  /// Keeps the person's text; the next save sends it.
  void keep(String key) => conflicts.remove(key);

  /// The title to save, or null when it is the stored one.
  String? get editedTitle {
    final text = title.text.trim();
    return text == _shown?.title ? null : text;
  }

  Map<String, String> get edited => {
    for (final MapEntry(:key, value: box) in sections.entries)
      if (box.text != (_shown?.sections[key] ?? '')) key: box.text,
  };

  /// Something is typed that is not saved. Before the first [show] nothing is.
  bool holdsEdits() =>
      _shown != null && (editedTitle != null || edited.isNotEmpty);

  void dispose() {
    title.dispose();
    for (final box in sections.values) {
      box.dispose();
    }
  }
}
