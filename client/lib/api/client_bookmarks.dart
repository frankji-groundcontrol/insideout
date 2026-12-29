part of 'client.dart';

/// Personal roadmap node bookmarks (shortcuts + configurable alert scope).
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

  Future<void> addBookmark(String nodeId, {String? notifyMode}) async {
    await _parse(
      await _exec(req.putBookmark(nodeId, notifyMode: notifyMode)),
      (d) => d,
    );
  }

  Future<void> setBookmarkNotifyMode(
    String nodeId,
    String notifyMode, {
    String? noticeId,
    int? eventRev,
  }) async {
    await _parse(
      await _exec(
        req.patchBookmark(
          nodeId,
          notifyMode,
          noticeId: noticeId,
          eventRev: eventRev,
        ),
      ),
      (d) => d,
    );
  }

  Future<void> removeBookmark(String nodeId) async {
    await _parse(await _exec(req.deleteBookmark(nodeId)), (d) => d);
  }
}
