import '../../api/client.dart';
import '../../api/models.dart';
import '../../chrome/time_ago.dart';

/// When a task is due, seen from today.
enum DueGroup { late, soon, week, later, none }

/// One line of the unfolded tree.
typedef WorkLine = ({RoadmapNode node, int depth});

/// Everything one person is in charge of, across projects: their roots and
/// the tasks below them, over the full trees those sit in.
class MyWork {
  MyWork({
    required this.userId,
    required List<MyRoadmapRoot> roots,
    required this.all,
    DateTime? today,
  }) : _today = _day(today ?? DateTime.now()) {
    for (final n in all) {
      _byId[n.id] = n;
      (_children[n.parentId] ??= []).add(n);
    }
    // A root deleted between the two reads is left out.
    this.roots = roots.where((r) => _byId.containsKey(r.read.node.id)).toList();
    for (final root in this.roots) {
      _collect(_byId[root.read.node.id]!, root);
    }
    // Roots with late work first, each group in the server's order.
    this.roots = [
      ...this.roots.where((r) => lateWithin(r.read.node) > 0),
      ...this.roots.where((r) => lateWithin(r.read.node) == 0),
    ];
  }

  /// One read for the roots, then one per project they sit in.
  static Future<MyWork> load(ApiClient api, String userId) async {
    final roots = await api.listMyRoadmap();
    final trees = await Future.wait([
      for (final id in {for (final r in roots) r.read.projectId})
        api.listRoadmap(id),
    ]);
    return MyWork(
      userId: userId,
      roots: roots,
      all: [for (final t in trees) ...t],
    );
  }

  final String userId;
  final List<RoadmapNode> all;
  late List<MyRoadmapRoot> roots;
  final DateTime _today;
  final _byId = <String, RoadmapNode>{};
  final _children = <String?, List<RoadmapNode>>{};
  final _rootOf = <String, MyRoadmapRoot>{};

  void _collect(RoadmapNode node, MyRoadmapRoot root) {
    _rootOf[node.id] = root;
    for (final child in childrenOf(node)) {
      _collect(child, root);
    }
  }

  /// A task within this person's trees, by id.
  RoadmapNode? task(String? id) => _rootOf.containsKey(id) ? _byId[id] : null;

  MyRoadmapRoot rootOf(RoadmapNode node) => _rootOf[node.id]!;

  List<RoadmapNode> childrenOf(RoadmapNode node) =>
      _children[node.id] ?? const [];

  /// The project and the tasks above [node], outermost first.
  List<String> pathOf(RoadmapNode node) {
    final above = <String>[];
    for (var p = _byId[node.parentId]; p != null; p = _byId[p.parentId]) {
      above.add(p.title);
    }
    return [rootOf(node).read.projectName, ...above.reversed];
  }

  /// The tree as unfolded: each root, then the children of every open task.
  List<WorkLine> lines(Set<String> open) {
    final out = <WorkLine>[];
    void add(RoadmapNode node, int depth) {
      out.add((node: node, depth: depth));
      if (!open.contains(node.id)) return;
      for (final child in childrenOf(node)) {
        add(child, depth + 1);
      }
    }

    for (final r in roots) {
      add(_byId[r.read.node.id]!, 0);
    }
    return out;
  }

  /// The person's own unfinished tasks by due date, earliest first. A task
  /// with sub-tasks and no date of its own is left to its sub-tasks.
  Map<DueGroup, List<RoadmapNode>> byDate() {
    final out = {for (final g in DueGroup.values) g: <RoadmapNode>[]};
    for (final n in _mine) {
      if (n.deadline == null && childrenOf(n).isNotEmpty) continue;
      out[dueGroup(n)]!.add(n);
    }
    for (final group in out.values) {
      group.sort((a, b) => (daysLeft(a) ?? 0).compareTo(daysLeft(b) ?? 0));
    }
    return out;
  }

  /// The person's own unfinished tasks that wait on unfinished work someone
  /// else is in charge of, with that work.
  List<({RoadmapNode node, List<RoadmapLink> on})> waiting() => [
    for (final n in _mine)
      if (_othersAhead(n) case final on when on.isNotEmpty) (node: n, on: on),
  ];

  List<RoadmapLink> _othersAhead(RoadmapNode n) => [
    for (final id in n.dependsOn)
      if (_byId[id] case final d? when !isFinished(d) && !_isMine(d))
        RoadmapLink(id: d.id, title: d.title, ownerName: d.ownerName),
    ...n.restrictedWaits,
  ];

  Iterable<RoadmapNode> get _mine =>
      all.where((n) => !isFinished(n) && _isMine(n));

  /// In one of this person's trees and not handed to someone else: the
  /// nearest owner at or above it is them, or nobody.
  bool _isMine(RoadmapNode node) {
    if (!_rootOf.containsKey(node.id)) return false;
    for (RoadmapNode? n = node; n != null; n = _byId[n.parentId]) {
      if (n.ownerId != null) return n.ownerId == userId;
    }
    return true;
  }

  /// How many late tasks sit at or below [node].
  int lateWithin(RoadmapNode node) => childrenOf(node).fold(
    dueGroup(node) == DueGroup.late ? 1 : 0,
    (sum, child) => sum + lateWithin(child),
  );

  /// Whole days from today to the due day: negative when late, null when
  /// there is no date or the task is finished.
  int? daysLeft(RoadmapNode node) {
    if (node.deadline == null || isFinished(node)) return null;
    final due = DateTime.tryParse(isoDate(node.deadline!));
    return due == null ? null : _day(due).difference(_today).inDays;
  }

  DueGroup dueGroup(RoadmapNode node) => switch (daysLeft(node)) {
    null => DueGroup.none,
    < 0 => DueGroup.late,
    <= 1 => DueGroup.soon,
    <= 7 => DueGroup.week,
    _ => DueGroup.later,
  };

  static bool isFinished(RoadmapNode n) =>
      n.status == 'done' || n.status == 'validated';

  /// The calendar day alone, in UTC so a clock change never shortens one.
  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
}
