import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/session/bookmarks.dart';

import '_bookmarks_test_helpers.dart';

class _FailingModeApi extends FakeBookmarksApi {
  _FailingModeApi(super.items);
  bool failMode = false;

  @override
  Future<void> setBookmarkNotifyMode(
    String nodeId,
    String notifyMode, {
    String? noticeId,
    int? eventRev,
  }) async {
    if (failMode) throw Exception('boom');
    return super.setBookmarkNotifyMode(
      nodeId,
      notifyMode,
      noticeId: noticeId,
      eventRev: eventRev,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  RoadmapBookmark bm(String id, String title) => RoadmapBookmark(
    read: RoadmapNodeRead(
      node: bookmarkNode(id, title),
      ancestors: const [],
      projectId: 'p1',
      projectName: 'Core',
    ),
  );

  test(
    'failed second write while post-add GET is still running still reconciles A',
    () async {
      final get2 = Completer<List<RoadmapBookmark>>();
      final get3 = Completer<List<RoadmapBookmark>>();
      var calls = 0;
      final api = _FailingModeApi(const []);
      api.onList = () {
        calls++;
        if (calls == 2) return get2.future;
        if (calls == 3) return get3.future;
        return Future.value(api.items);
      };
      final bookmarks = BookmarksController(bookmarkSession(api));
      addTearDown(bookmarks.dispose);
      await Future<void>.delayed(Duration.zero);

      await bookmarks.add('a'); // starts GET #2
      api.failMode = true;
      await expectLater(
        bookmarks.setNotifyMode('b', BookmarkNotifyMode.none),
        throwsException,
      );
      get2.complete(const []); // invalidated
      await Future<void>.delayed(Duration.zero);
      expect(calls, 3, reason: 'must re-run reconciliation GET after failure');
      get3.complete([bm('a', 'A')]);
      await Future<void>.delayed(Duration.zero);
      expect(bookmarks.items.map((b) => b.id), ['a']);
    },
  );

  test(
    'failed second write after post-add GET already applied keeps A without extra GET',
    () async {
      final get2 = Completer<List<RoadmapBookmark>>();
      var calls = 0;
      final api = _FailingModeApi(const []);
      api.onList = () {
        calls++;
        if (calls == 2) return get2.future;
        return Future.value(api.items);
      };
      final bookmarks = BookmarksController(bookmarkSession(api));
      addTearDown(bookmarks.dispose);
      await Future<void>.delayed(Duration.zero);

      await bookmarks.add('a'); // starts GET #2
      get2.complete([bm('a', 'A')]); // finishes and applies before write B runs
      await Future<void>.delayed(Duration.zero);
      api.failMode = true;
      await expectLater(
        bookmarks.setNotifyMode('b', BookmarkNotifyMode.none),
        throwsException,
      );
      await Future<void>.delayed(Duration.zero);
      expect(calls, 2);
      expect(bookmarks.items.map((b) => b.id), ['a']);
    },
  );
}
