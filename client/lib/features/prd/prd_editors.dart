import 'package:flutter/widgets.dart';

import '../../api/models.dart';

/// The PRD page's text boxes, told apart from the stored PRD they show: a box
/// the person has not touched follows what is stored, one they are editing is
/// left alone, and only edited text is sent on a save.
class PrdEditors {
  /// The title's key where it stands beside the sections.
  static const titleKey = 'title';

  final title = TextEditingController();
  final sections = {
    for (final key in prdSectionKeys) key: TextEditingController(),
  };
  Prd? _shown;

  /// Told at every change in a box.
  late final Listenable changes = Listenable.merge([title, ...sections.values]);

  /// The stored text of the title and of each section that changed while the
  /// person was editing it, until they choose.
  final conflicts = <String, String>{};

  /// What a save is sending now: its return is no one else's change.
  Map<String, String> sending = const {};

  /// The longest text the server takes (server/internal/store/prds.go
  /// MaxSectionRunes, api/prds.go handleUpdatePrd).
  static int limit(String key) => key == titleKey ? 200 : 10000;

  TextEditingController _box(String key) =>
      key == titleKey ? title : sections[key]!;

  String _typed(String key) =>
      key == titleKey ? title.text.trim() : sections[key]!.text;

  static String _stored(Prd? prd, String key) =>
      (key == titleKey ? prd?.title : prd?.sections[key]) ?? '';

  /// The title and the sections as they stand in the boxes.
  Map<String, String> get texts => {
    for (final key in [titleKey, ...sections.keys]) key: _typed(key),
  };

  /// How long the text of [key] is, counted as the server counts.
  int length(String key) => _typed(key).runes.length;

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
    for (final key in [titleKey, ...sections.keys]) {
      final was = _stored(old, key);
      final now = _stored(fresh, key);
      if (_typed(key) == was && was != now) _box(key).text = now;
      if (_typed(key) == now || sending[key] == now) {
        conflicts.remove(key);
      } else if (now != was) {
        conflicts[key] = now;
      }
    }
    _shown = fresh;
    return true;
  }

  /// Takes the stored text in place of the person's.
  void use(String key) {
    final stored = conflicts.remove(key);
    if (stored != null) _box(key).text = stored;
  }

  /// Keeps the person's text; the next save sends it.
  void keep(String key) => conflicts.remove(key);

  /// The title to save, or null when it is the stored one.
  String? get editedTitle {
    final text = _typed(titleKey);
    return text == _shown?.title ? null : text;
  }

  Map<String, String> get edited => {
    for (final key in sections.keys)
      if (_typed(key) != _stored(_shown, key)) key: _typed(key),
  };

  /// The edits a save must leave out, in page order: another version waits for
  /// the person's choice, the title is empty, or the text is too long.
  Iterable<String> get held =>
      [if (editedTitle != null) titleKey, ...edited.keys].where(
        (key) =>
            conflicts.containsKey(key) ||
            length(key) > limit(key) ||
            key == titleKey && length(key) == 0,
      );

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
