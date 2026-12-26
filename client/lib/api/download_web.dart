import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool downloadTextFile(
  String filename,
  String text, {
  String mime = 'text/plain',
}) {
  final url = _objectUrl(text, mime);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
  return true;
}

bool openPrintPage(String html) {
  final url = _objectUrl(html, 'text/html');
  final tab = web.window.open(url, '_blank');
  // Asked from here: the page itself has no script, nor may it run one.
  tab?.addEventListener('load', ((web.Event _) => tab.print()).toJS);
  // The new tab loads the object URL asynchronously; revoking immediately
  // would cancel that load, so give it a beat.
  web.window.setTimeout(
    (() => web.URL.revokeObjectURL(url)).toJS,
    _revokeDelayMs.toJS,
  );
  // package:web's open() returns null when the browser blocked the popup —
  // callers keep an inline fallback for exactly that case.
  return tab != null;
}

const int _revokeDelayMs = 60_000;

String _objectUrl(String text, String mime) {
  final blob = web.Blob(
    <JSAny>[text.toJS].toJS,
    web.BlobPropertyBag(type: mime),
  );
  return web.URL.createObjectURL(blob);
}
