import 'package:flutter/semantics.dart';
import 'package:web/web.dart' as web;

const _key = 'io.accessible';

/// Makes typing work in Safari with a screen reader.
///
/// Flutter picks its text input for good at the first field in use, and the
/// login page has one from the start. Turning accessibility on after that
/// leaves two inputs per field, and in Safari what is typed goes to the one
/// nobody listens to. So the page starts again, once per tab, with
/// accessibility on from the beginning.
void keepSafariAccessible() {
  if (!web.window.navigator.vendor.startsWith('Apple')) return;
  final binding = SemanticsBinding.instance;
  if (web.window.sessionStorage.getItem(_key) != null) {
    binding.ensureSemantics();
    return;
  }
  void restart() {
    if (!binding.semanticsEnabled) return;
    binding.removeSemanticsEnabledListener(restart);
    web.window.sessionStorage.setItem(_key, '1');
    web.window.location.reload();
  }

  binding.addSemanticsEnabledListener(restart);
}
