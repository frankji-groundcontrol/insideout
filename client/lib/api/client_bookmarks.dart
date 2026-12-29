part of 'client.dart';

/// Personal roadmap node bookmarks (shortcuts + subtree alert subscriptions).
mixin _BookmarkVerbs on _ApiCore {
  Future<List<RoadmapBookmark>> listBookmarks() async {
    final res = await _exec(req.getBookmarks());
    return _parse(
      res,
      (d) => (d as List)
          .map((e) => RoadmapBookmark.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<void> addBookmark(String nodeId) async {
    await _parse(await _exec(req.putBookmark(nodeId)), (d) => d);
  }

  Future<void> removeBookmark(String nodeId) async {
    await _parse(await _exec(req.deleteBookmark(nodeId)), (d) => d);
  }
}
