@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/coach_agent/draft_store_web.dart';
import 'package:web/web.dart' as web;

// Runs in Chrome: `flutter test --platform chrome test/web`.
void main() {
  test('a draft lives in this tab and can be forgotten', () {
    expect(readDraft('coach.u.p.text'), isNull);
    writeDraft('coach.u.p.text', 'Hello');
    expect(web.window.sessionStorage.getItem('coach.u.p.text'), 'Hello');
    expect(readDraft('coach.u.p.text'), 'Hello');
    writeDraft('coach.u.p.text', null);
    expect(readDraft('coach.u.p.text'), isNull);
  });
}
