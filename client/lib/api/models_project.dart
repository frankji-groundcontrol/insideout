class Project {
  Project({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.description,
    required this.status,
    required this.repoUrl,
    required this.createdAt,
    required this.flagged,
    this.latestUpdateKind,
    this.latestUpdateContent,
    this.latestUpdateAt,
    this.latestUpdateAuthor = '',
    this.ownerId,
    this.prdId,
    this.canWritePlan = false,
    this.access = 'view',
    this.restricted = false,
  });

  final String id;
  final String workspaceId;
  final String title;
  final String description;
  final String status;
  final String repoUrl;
  final String createdAt;
  final bool flagged;
  final String? latestUpdateKind;
  final String? latestUpdateContent;
  final String? latestUpdateAt;
  final String latestUpdateAuthor;

  /// The project owner: with workspace admins, the one who writes its plan.
  final String? ownerId;

  /// The PRD the project was built from; null for one made by hand.
  final String? prdId;

  /// Whether the caller may replace the plan and decide on proposals (owner
  /// or workspace admin).
  final bool canWritePlan;

  /// The caller's level: none (they may know its name alone), view, edit or
  /// manage.
  final String access;

  /// Only named people open it.
  final bool restricted;

  /// Whether the caller may change its details and tasks.
  bool get canEdit => canWritePlan || access == 'edit' || access == 'manage';

  factory Project.fromJson(Map<String, dynamic> j) => Project(
    id: j['id'] as String,
    workspaceId: j['workspaceId'] as String,
    title: j['title'] as String,
    description: (j['description'] as String?) ?? '',
    status: j['status'] as String,
    repoUrl: (j['repoUrl'] as String?) ?? '',
    createdAt: j['createdAt'] as String,
    flagged: (j['flagged'] as bool?) ?? false,
    latestUpdateKind: j['latestUpdateKind'] as String?,
    latestUpdateContent: j['latestUpdateContent'] as String?,
    latestUpdateAt: j['latestUpdateAt'] as String?,
    latestUpdateAuthor: (j['latestUpdateAuthor'] as String?) ?? '',
    ownerId: j['ownerId'] as String?,
    prdId: j['prdId'] as String?,
    canWritePlan: (j['canWritePlan'] as bool?) ?? false,
    access: (j['access'] as String?) ?? 'view',
    restricted: j['restricted'] == true,
  );
}

/// One row of GET /workspaces/{id}/prds: every PRD of the workspace, so a
/// teammate or the approving admin can find one they did not write.
class WorkspacePrd {
  WorkspacePrd({
    required this.id,
    required this.title,
    required this.status,
    required this.authorName,
    required this.updatedAt,
    this.projectId,
  });

  final String id;
  final String title;
  final String status;
  final String authorName;
  final String updatedAt;
  final String? projectId;

  factory WorkspacePrd.fromJson(Map<String, dynamic> j) => WorkspacePrd(
    id: j['id'] as String,
    title: j['title'] as String,
    status: j['status'] as String,
    authorName: (j['authorName'] as String?) ?? '',
    updatedAt: j['updatedAt'] as String,
    projectId: j['projectId'] as String?,
  );
}

class ProposalItem {
  ProposalItem({
    required this.action,
    required this.title,
    this.parentHint = '',
  });

  final String action;
  final String title;
  final String parentHint;

  factory ProposalItem.fromJson(Map<String, dynamic> j) => ProposalItem(
    action: (j['action'] as String?) ?? 'add_node',
    title: j['title'] as String,
    parentHint: (j['parentHint'] as String?) ?? '',
  );
}

class ProjectUpdate {
  ProjectUpdate({
    required this.id,
    required this.kind,
    required this.content,
    required this.createdAt,
    this.committedAt,
    required this.authorId,
    this.authorName = '',
    this.toName = '',
    this.items = const [],
    this.decision = '',
  });

  final String id;
  final String kind;
  final String content;
  final String createdAt;

  /// When a synced commit was made, in local time; null when not known.
  final DateTime? committedAt;
  final String authorId;
  final String authorName;

  /// Who got the task, on a line about a handover.
  final String toName;
  final List<ProposalItem> items;

  /// "accepted" or "rejected" once a human has decided a proposal.
  final String decision;

  factory ProjectUpdate.fromJson(Map<String, dynamic> j) => ProjectUpdate(
    id: j['id'] as String,
    kind: j['kind'] as String,
    content: j['content'] as String,
    createdAt: j['createdAt'] as String,
    committedAt: DateTime.tryParse(
      j['committedAt'] as String? ?? '',
    )?.toLocal(),
    authorId: j['authorId'] as String,
    authorName: (j['authorName'] as String?) ?? '',
    toName: (j['toName'] as String?) ?? '',
    items: ((j['items'] as List?) ?? const [])
        .map((e) => ProposalItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    decision: j['decision'] as String? ?? '',
  );
}

/// One page of a project's updates and the cursor of the next, older one.
typedef UpdatesPage = ({List<ProjectUpdate> updates, String? nextCursor});

/// GET /projects/{id}: the project, the newest page of its updates and the
/// cursor of the next, older page (null when this page reaches the first).
class ProjectDetail {
  ProjectDetail({
    required this.project,
    this.updates = const [],
    this.nextCursor,
  });

  final Project project;
  final List<ProjectUpdate> updates;
  final String? nextCursor;

  factory ProjectDetail.fromJson(Map<String, dynamic> j) => ProjectDetail(
    project: Project.fromJson(j),
    updates: ((j['updates'] as List?) ?? const [])
        .map((e) => ProjectUpdate.fromJson(e as Map<String, dynamic>))
        .toList(),
    nextCursor: j['nextCursor'] as String?,
  );
}

class Idea {
  Idea({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.content,
    required this.status,
    required this.createdAt,
    this.prdId,
  });

  final String id;
  final String workspaceId;
  final String title;
  final String content;
  final String status;
  final String createdAt;
  final String? prdId;

  factory Idea.fromJson(Map<String, dynamic> j) => Idea(
    id: j['id'] as String,
    workspaceId: j['workspaceId'] as String,
    title: j['title'] as String,
    content: (j['content'] as String?) ?? '',
    status: j['status'] as String,
    createdAt: j['createdAt'] as String,
    prdId: j['prdId'] as String?,
  );
}
