final _kept = <String, String>{};

/// Unsent coach text by key, for as long as the app runs.
String? readDraft(String key) => _kept[key];

/// Null forgets it.
void writeDraft(String key, String? text) =>
    text == null ? _kept.remove(key) : _kept[key] = text;
