import 'dart:math' as math;

import '../../api/models.dart';

/// How many nodes sit beneath [node] in [all] — what the server's cascade
/// (roadmap_nodes.parent_id is ON DELETE CASCADE) deletes along with it.
int roadmapDescendantCount(List<RoadmapNode> all, RoadmapNode node) {
  var count = 0;
  for (final child in all.where((n) => n.parentId == node.id)) {
    count += 1 + roadmapDescendantCount(all, child);
  }
  return count;
}

/// The nodes [all] starts from: those with no parent in the list. In a
/// subtree read that is the opened node, whose parent lies outside it.
List<RoadmapNode> roadmapRoots(List<RoadmapNode> all) {
  final ids = {for (final n in all) n.id};
  return all.where((n) => !ids.contains(n.parentId)).toList()
    ..sort((a, b) => a.position.compareTo(b.position));
}

/// [all] as the tree reads: each node, then what sits below it, siblings in
/// their order.
List<RoadmapNode> roadmapInOrder(List<RoadmapNode> all) {
  final below = <String?, List<RoadmapNode>>{};
  for (final n in all) {
    (below[n.parentId] ??= []).add(n);
  }
  List<RoadmapNode> from(List<RoadmapNode> level) => [
    for (final n in level) ...[
      n,
      ...from(
        [...?below[n.id]]..sort((a, b) => a.position.compareTo(b.position)),
      ),
    ],
  ];
  return from(roadmapRoots(all));
}

/// The caller's work tree within [all]: every node [userId] owns or that
/// sits below one they own. Its roots are their topmost owned nodes.
List<RoadmapNode> roadmapMine(List<RoadmapNode> all, String userId) {
  final byId = {for (final n in all) n.id: n};
  bool mine(RoadmapNode? n) =>
      n != null && (n.ownerId == userId || mine(byId[n.parentId]));
  return all.where(mine).toList();
}

/// Whether the caller may write what [node] hangs from, a task or, for a
/// top-level one, the project ([projectEditor]): then they may move, delete
/// or re-own it.
bool roadmapParentWritable(
  List<RoadmapNode> all,
  RoadmapNode node, {
  bool projectEditor = false,
}) => node.parentId == null
    ? projectEditor
    : all.any((n) => n.id == node.parentId && n.canWrite);

/// The owner [node] holds through an ancestor (ownership is inherited): the
/// nearest owned node above it in [all], else, in an opened tree, the
/// nearest owned entry of [above] (its ancestors, root first) named from
/// [names]. Null when [node] has an owner of its own or nothing above does.
({String name, String via})? roadmapInheritedOwner(
  List<RoadmapNode> all,
  RoadmapNode node, {
  List<RoadmapNodeRef> above = const [],
  Map<String, String> names = const {},
}) {
  if (node.ownerId != null) return null;
  final byId = {for (final n in all) n.id: n};
  for (var p = byId[node.parentId]; p != null; p = byId[p.parentId]) {
    if (p.ownerId != null) return (name: p.ownerName, via: p.title);
  }
  for (final a in above.reversed) {
    if (a.ownerId != null) return (name: names[a.ownerId] ?? '', via: a.title);
  }
  return null;
}

/// The place [node] takes when it moves up or down among its siblings: the
/// place of the one it passes. Null where it is the first or the last.
({int? up, int? down}) roadmapMoves(List<RoadmapNode> all, RoadmapNode node) {
  final siblings =
      all
          .where(
            (n) => n.projectId == node.projectId && n.parentId == node.parentId,
          )
          .toList()
        ..sort((a, b) => a.position.compareTo(b.position));
  final at = siblings.indexWhere((n) => n.id == node.id);
  if (at < 0) return (up: null, down: null);
  return (
    up: at == 0 ? null : siblings[at - 1].position,
    down: at == siblings.length - 1
        ? null
        : math.max(siblings[at + 1].position, node.position + 1),
  );
}

/// [nodes] with the open work first, the nearest date leading, and finished
/// work last.
List<RoadmapNode> roadmapOpenFirst(List<RoadmapNode> nodes) {
  bool finished(RoadmapNode n) => n.status == 'done' || n.status == 'validated';
  // Dates are RFC 3339 in UTC, so they sort as text; no date comes after.
  String due(RoadmapNode n) => (n.deadline ?? '').isEmpty ? '~' : n.deadline!;
  return [...nodes]..sort((a, b) {
    if (finished(a) != finished(b)) return finished(a) ? 1 : -1;
    final byDue = due(a).compareTo(due(b));
    return byDue != 0 ? byDue : a.position.compareTo(b.position);
  });
}
