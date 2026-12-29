import 'models_deadline.dart';
import 'models_my_roadmap.dart';
import 'models_prd_link.dart';

class RoadmapNode {
  RoadmapNode({
    required this.id,
    required this.projectId,
    required this.title,
    required this.description,
    required this.status,
    required this.position,
    this.deadline,
    this.pressure,
    this.daysLeft,
    this.agreement,
    this.parentId,
    this.creatorName,
    this.editorName,
    this.acceptance = '',
    this.ownerId,
    this.ownerName = '',
    this.validationReason = '',
    this.completionReason = '',
    this.canWrite = false,
    this.parentWritable = false,
    this.rollup = const RoadmapRollup(),
    this.dependsOn = const [],
    this.access = 'view',
    this.restricted = false,
    this.restrictedWaits = const [],
    this.prd,
  });

  final String id;
  final String projectId;
  final String? parentId;
  final String title;
  final String description;
  final String status;
  final int position;
  final String? deadline;
  final String? pressure;
  final int? daysLeft; // to the day it is due, below 0 once late
  final DeadlineAgreement? agreement;
  final String? creatorName;
  final String? editorName;

  /// The sentence that says what done means ('' when unset), and the one
  /// human owner of a Now execution item.
  final String acceptance;
  final String? ownerId;
  final String ownerName;

  /// Why a validated node counts as validated ('' when unset) — the
  /// human confirm's own words.
  final String validationReason;

  /// The person's word that marked this node done with no evidence ('' when unset).
  final String completionReason;

  /// The caller may write this node (the server's authority rule): write
  /// controls show only where they would succeed.
  final bool canWrite;

  /// The caller has Edit on this node's parent (or project for a root),
  /// matching server requireNodeManager even inside opened child subtrees.
  final bool parentWritable;

  /// The leaves at or below this node (a leaf counts itself).
  final RoadmapRollup rollup;

  /// The nodes this one waits on, anywhere in the project: the merges a
  /// tree cannot draw. Oldest link first.
  final List<String> dependsOn;

  /// The caller's level on this node: view, edit or manage.
  final String access;

  /// Only named people open the node: it does not follow what it hangs from.
  final bool restricted;

  /// The unfinished nodes in [dependsOn] the caller cannot open.
  final List<RoadmapLink> restrictedWaits;

  /// The PRD section this node comes from, when the caller can open the PRD.
  final PrdLink? prd;

  factory RoadmapNode.fromJson(Map<String, dynamic> j) => RoadmapNode(
    id: j['id'] as String,
    projectId: j['projectId'] as String,
    parentId: j['parentId'] as String?,
    title: j['title'] as String,
    description: (j['description'] as String?) ?? '',
    status: j['status'] as String,
    position: (j['position'] as num?)?.toInt() ?? 0,
    deadline: j['deadline'] as String?,
    pressure: j['pressure'] as String?,
    daysLeft: j['daysLeft'] as int?,
    agreement: DeadlineAgreement.maybe(j['agreement']),
    creatorName: j['creatorName'] as String?,
    editorName: j['editorName'] as String?,
    acceptance: (j['acceptance'] as String?) ?? '',
    ownerId: j['ownerId'] as String?,
    ownerName: (j['ownerName'] as String?) ?? '',
    validationReason: (j['validationReason'] as String?) ?? '',
    completionReason: (j['completionReason'] as String?) ?? '',
    canWrite: (j['canWrite'] as bool?) ?? false,
    parentWritable: (j['parentWritable'] as bool?) ?? false,
    rollup: j['rollup'] is Map<String, dynamic>
        ? RoadmapRollup.fromJson(j['rollup'] as Map<String, dynamic>)
        : const RoadmapRollup(),
    dependsOn: [
      for (final id in (j['dependsOn'] as List?) ?? const []) id as String,
    ],
    access: (j['access'] as String?) ?? 'view',
    restricted: (j['restricted'] as bool?) ?? false,
    restrictedWaits: roadmapLinks(j['restrictedWaits']),
    prd: PrdLink.maybe(j['prd']),
  );
}

/// Leaf counts under a node; done includes validated, as in Progress.
class RoadmapRollup {
  const RoadmapRollup({
    this.leaves = 0,
    this.done = 0,
    this.validated = 0,
    this.earliestDeadline,
  });

  final int leaves;
  final int done;
  final int validated;

  /// The earliest deadline among the unfinished leaves, if any.
  final String? earliestDeadline;

  factory RoadmapRollup.fromJson(Map<String, dynamic> j) => RoadmapRollup(
    leaves: (j['leaves'] as num?)?.toInt() ?? 0,
    done: (j['done'] as num?)?.toInt() ?? 0,
    validated: (j['validated'] as num?)?.toInt() ?? 0,
    earliestDeadline: j['earliestDeadline'] as String?,
  );
}

class RoadmapNodeRef {
  const RoadmapNodeRef({required this.id, required this.title, this.ownerId});

  final String id;
  final String title;

  /// The ancestor's own owner, if any: what an opened tree inherits.
  final String? ownerId;

  factory RoadmapNodeRef.fromJson(Map<String, dynamic> j) => RoadmapNodeRef(
    id: j['id'] as String,
    title: j['title'] as String,
    ownerId: j['ownerId'] as String?,
  );
}

/// GET /roadmap/{nid}: the node, its ancestors root first, and its project.
class RoadmapNodeRead {
  const RoadmapNodeRead({
    required this.node,
    required this.ancestors,
    required this.projectId,
    required this.projectName,
  });

  final RoadmapNode node;
  final List<RoadmapNodeRef> ancestors;
  final String projectId;
  final String projectName;

  factory RoadmapNodeRead.fromJson(Map<String, dynamic> j) => RoadmapNodeRead(
    node: RoadmapNode.fromJson(j['node'] as Map<String, dynamic>),
    ancestors: ((j['ancestors'] as List?) ?? const [])
        .map((e) => RoadmapNodeRef.fromJson(e as Map<String, dynamic>))
        .toList(),
    projectId: j['projectId'] as String,
    projectName: (j['projectName'] as String?) ?? '',
  );
}

/// One row of a node's assignment history (delegate, handback, cleared).
class NodeAssignment {
  const NodeAssignment({
    required this.kind,
    required this.createdAt,
    this.fromName,
    this.toName,
    this.assignedByName,
    this.toUserId,
    this.assignedBy,
    this.note = '',
  });

  final String kind;
  final String? fromName;
  final String? toName;
  final String? assignedByName;
  final String? toUserId;
  final String? assignedBy;
  final String note;
  final String createdAt;

  factory NodeAssignment.fromJson(Map<String, dynamic> j) => NodeAssignment(
    kind: j['kind'] as String,
    fromName: j['fromName'] as String?,
    toName: j['toName'] as String?,
    assignedByName: j['assignedByName'] as String?,
    toUserId: j['toUserId'] as String?,
    assignedBy: j['assignedBy'] as String?,
    note: (j['note'] as String?) ?? '',
    createdAt: j['createdAt'] as String,
  );
}

/// One sub-task the AI drafted for a node (the 200 body of POST
/// /roadmap/{id}/expand). A draft writes nothing: the person reviews these and
/// only confirming sends them back to be created.
class DraftSubtask {
  const DraftSubtask({required this.title, this.description = ''});

  final String title;
  final String description;

  /// The server omits an empty description, so it is optional here.
  factory DraftSubtask.fromJson(Map<String, dynamic> j) => DraftSubtask(
    title: j['title'] as String,
    description: (j['description'] as String?) ?? '',
  );

  /// The shape the confirm route reads back.
  Map<String, dynamic> toJson() => {'title': title, 'description': description};
}

class PresenceEntry {
  PresenceEntry({
    required this.sessionId,
    required this.userId,
    required this.name,
  });

  final String sessionId;
  final String userId;
  final String name;

  factory PresenceEntry.fromJson(Map<String, dynamic> j) => PresenceEntry(
    sessionId: j['sessionId'] as String,
    userId: j['userId'] as String,
    name: j['name'] as String,
  );
}

/// One row of GET /roadmap/{id}/evidence: a node's delivery evidence, newest
/// first. [observedAt] is set on a human validation observation only,
/// [committedAt], in local time, on a commit whose date is known.
class NodeEvidence {
  NodeEvidence({
    required this.id,
    required this.nodeId,
    required this.kind,
    required this.detail,
    required this.sourceUrl,
    required this.createdAt,
    this.observedAt,
    this.committedAt,
  });

  final String id;
  final String nodeId;
  final String kind;
  final String detail;
  final String sourceUrl;
  final String createdAt;
  final String? observedAt;
  final DateTime? committedAt;

  factory NodeEvidence.fromJson(Map<String, dynamic> j) => NodeEvidence(
    id: j['id'] as String,
    nodeId: j['nodeId'] as String,
    kind: (j['kind'] as String?) ?? '',
    detail: (j['detail'] as String?) ?? '',
    sourceUrl: (j['sourceUrl'] as String?) ?? '',
    createdAt: j['createdAt'] as String,
    observedAt: j['observedAt'] as String?,
    committedAt: DateTime.tryParse(
      j['committedAt'] as String? ?? '',
    )?.toLocal(),
  );
}

/// What a delete of a node takes along: the tasks below it, and how many tasks
/// of the whole branch are finished and how much evidence it holds.
typedef RoadmapBranch = ({int subtasks, int finished, int evidence});

/// From the server's counts, which count the node itself.
RoadmapBranch branchCounts({
  int? live,
  int? evidence,
  int? done,
  int? validated,
}) => (
  subtasks: (live ?? 1) - 1,
  finished: (done ?? 0) + (validated ?? 0),
  evidence: evidence ?? 0,
);
