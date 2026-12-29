import 'models_roadmap.dart';

/// One personal bookmark from GET /bookmarks: the node, its ancestors, its
/// project, its workspace, and when it was bookmarked.
class RoadmapBookmark {
  const RoadmapBookmark({
    required this.read,
    this.workspaceId = '',
    this.createdAt = '',
  });

  final RoadmapNodeRead read;
  final String workspaceId;
  final String createdAt;

  String get id => read.node.id;

  /// Always includes the node id so multiple parentless root goals in the same
  /// project keep distinct routes, active chip states, and bookmark buttons.
  String get path => '/projects/${read.projectId}/roadmap/${read.node.id}';

  factory RoadmapBookmark.fromJson(Map<String, dynamic> j) => RoadmapBookmark(
    read: RoadmapNodeRead.fromJson(j),
    workspaceId: (j['workspaceId'] as String?) ?? '',
    createdAt: (j['createdAt'] as String?) ?? '',
  );
}
