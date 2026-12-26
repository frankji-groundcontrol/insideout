@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/session/storage_watch.dart';
import 'package:web/web.dart' as web;

// Runs in Chrome: `flutter test --platform chrome test/web`.
void main() {
  test('a write of another tab is noticed', () {
    var times = 0;
    onStorageChange(() => times++);
    web.window.dispatchEvent(web.StorageEvent('storage'));
    expect(times, 1);
  });
}
