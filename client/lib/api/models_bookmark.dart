import 'models_my_roadmap.dart';
import 'models_roadmap.dart';

/// Allowed bookmark notification scopes.
enum BookmarkNotifyMode { none, node, subtree }

BookmarkNotifyMode parseBookmarkNotifyMode(String? raw) => switch (raw) {
  'none' => BookmarkNotifyMode.none,
  'node' => BookmarkNotifyMode.node,
  _ => BookmarkNotifyMode.subtree,
};

String bookmarkNotifyModeKey(BookmarkNotifyMode mode) => mode.name;

/// One personal bookmark from GET /bookmarks: the node, its ancestors, its
/// project, its workspace, its notification scope, and live subtree health.
class RoadmapBookmark {
  const RoadmapBookmark({
    required this.read,
    this.workspaceId = '',
    this.notifyMode = BookmarkNotifyMode.subtree,
    this.late = 0,
    this.waitsOn = const [],
    this.blocking = const [],
    this.unreadCount = 0,
    this.createdAt = '',
  });

  final RoadmapNodeRead read;
  final String workspaceId;
  final BookmarkNotifyMode notifyMode;
  final int late;
  final List<RoadmapLink> waitsOn;
  final List<RoadmapLink> blocking;
  final int unreadCount;
  final String createdAt;

  String get id => read.node.id;
  bool get pressed => late > 0 || waitsOn.isNotEmpty || blocking.isNotEmpty;

  /// Always includes the node id so multiple parentless root goals in the same
  /// project keep distinct routes, active chip states, and bookmark buttons.
  String get path => '/projects/${read.projectId}/roadmap/${read.node.id}';

  /// Preserves the active roadmap view query when jumping between shortcuts.
  String pathWithView(String? view) {
    if (view == null || view.isEmpty || view == 'progress') return path;
    return '$path?view=$view';
  }

  RoadmapBookmark copyWith({
    BookmarkNotifyMode? notifyMode,
    int? unreadCount,
  }) => RoadmapBookmark(
    read: read,
    workspaceId: workspaceId,
    notifyMode: notifyMode ?? this.notifyMode,
    late: late,
    waitsOn: waitsOn,
    blocking: blocking,
    unreadCount: unreadCount ?? this.unreadCount,
    createdAt: createdAt,
  );

  factory RoadmapBookmark.fromJson(Map<String, dynamic> j) => RoadmapBookmark(
    read: RoadmapNodeRead.fromJson(j),
    workspaceId: (j['workspaceId'] as String?) ?? '',
    notifyMode: parseBookmarkNotifyMode(j['notifyMode'] as String?),
    late: (j['late'] as num?)?.toInt() ?? 0,
    waitsOn: roadmapLinks(j['waitsOn']),
    blocking: roadmapLinks(j['blocking']),
    unreadCount: (j['unreadCount'] as num?)?.toInt() ?? 0,
    createdAt: (j['createdAt'] as String?) ?? '',
  );
}
