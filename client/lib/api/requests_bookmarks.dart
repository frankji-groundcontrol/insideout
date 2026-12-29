import 'requests.dart';

ApiCall getBookmarks() => const ApiCall('GET', '/bookmarks');

ApiCall putBookmark(String nodeId, {String? notifyMode}) => ApiCall(
  'PUT',
  '/roadmap/$nodeId/bookmark',
  notifyMode == null ? null : {'notifyMode': notifyMode},
);

ApiCall patchBookmark(
  String nodeId,
  String notifyMode, {
  String? noticeId,
  int? eventRev,
}) => ApiCall('PATCH', '/roadmap/$nodeId/bookmark', {
  'notifyMode': notifyMode,
  if (noticeId != null && eventRev != null) ...{
    'noticeId': noticeId,
    'eventRev': eventRev,
  },
});

ApiCall deleteBookmark(String nodeId) =>
    ApiCall('DELETE', '/roadmap/$nodeId/bookmark');
