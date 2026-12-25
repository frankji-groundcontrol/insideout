import 'package:web/web.dart' as web;

/// Unsent coach text by key, for as long as the browser tab lives.
String? readDraft(String key) {
  try {
    return web.window.sessionStorage.getItem(key);
  } catch (_) {
    return null; // storage is blocked: the text lives in the box alone
  }
}

/// Null forgets it.
void writeDraft(String key, String? text) {
  try {
    text == null
        ? web.window.sessionStorage.removeItem(key)
        : web.window.sessionStorage.setItem(key, text);
  } catch (_) {} // blocked or full: as above
}
