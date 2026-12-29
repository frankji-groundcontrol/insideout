import 'package:flutter/material.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/bookmarks.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

class FakeBookmarksApi extends ApiClient {
  FakeBookmarksApi(this.items)
    : super(
        baseUrl: 'http://test',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (_, _) async {},
        clearTokens: () async {},
      );

  List<RoadmapBookmark> items;
  Future<List<RoadmapBookmark>> Function()? onList;
  Future<void> Function(String nodeId)? onRemove;
  final added = <String>[];
  final modes = <String, String>{};
  final removed = <String>[];

  @override
  Future<List<RoadmapBookmark>> listBookmarks() =>
      onList != null ? onList!() : Future.value(items);

  @override
  Future<void> addBookmark(String nodeId, {String? notifyMode}) async {
    added.add(nodeId);
    if (notifyMode != null) modes[nodeId] = notifyMode;
    if (!items.any((b) => b.id == nodeId)) {
      items = [
        ...items,
        RoadmapBookmark(
          read: RoadmapNodeRead(
            node: bookmarkNode(nodeId, 'Added $nodeId'),
            ancestors: const [],
            projectId: 'p1',
            projectName: 'Core',
          ),
          notifyMode: parseBookmarkNotifyMode(notifyMode),
        ),
      ];
    }
  }

  @override
  Future<void> setBookmarkNotifyMode(
    String nodeId,
    String notifyMode, {
    String? noticeId,
    int? eventRev,
  }) async {
    modes[nodeId] = notifyMode;
    items = [
      for (final b in items)
        if (b.id == nodeId)
          b.copyWith(notifyMode: parseBookmarkNotifyMode(notifyMode))
        else
          b,
    ];
  }

  @override
  Future<void> removeBookmark(String nodeId) async {
    if (onRemove != null) await onRemove!(nodeId);
    removed.add(nodeId);
    items = items.where((b) => b.id != nodeId).toList();
  }
}

class FailingAddBookmarksApi extends FakeBookmarksApi {
  FailingAddBookmarksApi(this._future) : super(const []);
  final Future<List<RoadmapBookmark>> _future;

  @override
  Future<List<RoadmapBookmark>> listBookmarks() => _future;

  @override
  Future<void> addBookmark(String nodeId, {String? notifyMode}) async =>
      throw Exception('network down');
}

RoadmapNode bookmarkNode(String id, String title, {String? parentId}) =>
    RoadmapNode(
      id: id,
      projectId: 'p1',
      parentId: parentId,
      title: title,
      description: '',
      status: 'in_progress',
      position: 0,
    );

Session bookmarkSession(FakeBookmarksApi api) => Session()
  ..api = api
  ..user = UserProfile(
    id: 'u1',
    username: 'alice',
    email: 'alice@example.com',
    bio: '',
    keywords: const [],
  );

Widget wrapBookmarkWidget({
  required Widget child,
  required Session session,
  required BookmarksController bookmarks,
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider.value(value: session),
    ChangeNotifierProvider.value(value: bookmarks),
    ChangeNotifierProvider(create: (_) => Appearance()),
  ],
  child: MaterialApp(
    theme: cobaltTheme(Cobalt.light, brightness: Brightness.light),
    home: Scaffold(body: child),
  ),
);
