import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool Function()? _hasEdits;

final _ask = ((web.Event event) {
  if (_hasEdits?.call() ?? false) event.preventDefault();
}).toJS;

/// Closing or reloading the tab asks first while [hasEdits]; null stops that.
void askOnClosingTab(bool Function()? hasEdits) {
  _hasEdits = hasEdits;
  hasEdits == null
      ? web.window.removeEventListener('beforeunload', _ask)
      : web.window.addEventListener('beforeunload', _ask);
}
