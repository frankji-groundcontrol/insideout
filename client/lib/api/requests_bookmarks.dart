import 'requests.dart';

ApiCall getBookmarks() => const ApiCall('GET', '/bookmarks');

ApiCall putBookmark(String nodeId) => ApiCall('PUT', '/roadmap/$nodeId/bookmark');

ApiCall deleteBookmark(String nodeId) =>
    ApiCall('DELETE', '/roadmap/$nodeId/bookmark');
