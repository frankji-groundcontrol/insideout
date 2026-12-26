class Prd {
  Prd({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.sections,
    required this.status,
    required this.currentRevision,
    required this.updatedAt,
    this.authorId,
    this.projectId,
    this.access = 'edit',
    this.restricted = false,
    this.reviewNote = '',
  });

  final String id;
  final String workspaceId;
  final String title;
  final Map<String, String> sections;
  final String status;
  final int currentRevision;
  final String updatedAt;
  final String? authorId;
  final String? projectId;

  /// The caller's level: view, edit or manage. Absent, the server decides.
  final String access;

  /// Only named people open it.
  final bool restricted;

  /// Why it was rejected, until it goes to review again.
  final String reviewNote;

  factory Prd.fromJson(Map<String, dynamic> j) => Prd(
    id: j['id'] as String,
    workspaceId: j['workspaceId'] as String,
    title: j['title'] as String,
    sections: ((j['sections'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
    ),
    status: j['status'] as String,
    currentRevision: (j['currentRevision'] as num?)?.toInt() ?? 0,
    updatedAt: j['updatedAt'] as String,
    authorId: j['authorId'] as String?,
    projectId: j['projectId'] as String?,
    access: (j['access'] as String?) ?? 'edit',
    restricted: j['restricted'] == true,
    reviewNote: (j['reviewNote'] as String?) ?? '',
  );
}

/// What a delete takes along; the tasks stay and lose their link.
class PrdContents {
  const PrdContents({
    this.chats = 0,
    this.revisions = 0,
    this.commits = 0,
    this.tasks = 0,
  });

  final int chats, revisions, commits, tasks;

  factory PrdContents.fromJson(Map<String, dynamic> j) => PrdContents(
    chats: j['chats'] as int,
    revisions: j['revisions'] as int,
    commits: j['commits'] as int,
    tasks: j['tasks'] as int,
  );
}

const prdSectionKeys = [
  'background',
  'users',
  'goals',
  'nonGoals',
  'stories',
  'requirements',
  'constraints',
  'risks',
];

class PrdRevision {
  PrdRevision({
    required this.id,
    required this.revision,
    this.title,
    required this.createdAt,
    this.createdByName = '',
    this.note,
    this.sections = const {},
  });

  final String id;
  final int revision;

  /// Null in a revision from before titles were kept.
  final String? title;
  final String createdAt;
  final String createdByName;
  final String? note;
  final Map<String, String> sections;

  factory PrdRevision.fromJson(Map<String, dynamic> j) => PrdRevision(
    id: j['id'] as String,
    revision: (j['revision'] as num?)?.toInt() ?? 0,
    title: j['title'] as String?,
    createdAt: j['createdAt'] as String,
    createdByName: j['createdByName'] as String? ?? '',
    note: j['note'] as String?,
    sections: ((j['sections'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
    ),
  );
}

class PrdCommit {
  PrdCommit({
    required this.id,
    required this.revision,
    required this.name,
    required this.primaryAudience,
    required this.createdAt,
    this.changeSummary = '',
    this.decisionNote = '',
    this.unresolved = const [],
    this.diffCounts = const {},
    this.diffSections = const {},
    this.committedByName,
  });

  final String id;
  final int revision;
  final String name;
  final String primaryAudience;
  final String createdAt;
  final String changeSummary;
  final String decisionNote;
  final List<String> unresolved;
  final Map<String, int> diffCounts;
  final Map<String, String> diffSections;
  final String? committedByName;

  factory PrdCommit.fromJson(Map<String, dynamic> j) {
    final diff = (j['diff'] as Map?) ?? const {};
    final counts = (diff['counts'] as Map?) ?? const {};
    final sections = (diff['sections'] as Map?) ?? const {};
    return PrdCommit(
      id: j['id'] as String,
      revision: (j['revision'] as num?)?.toInt() ?? 0,
      name: j['name'] as String,
      primaryAudience: j['primaryAudience'] as String,
      createdAt: j['createdAt'] as String,
      changeSummary: j['changeSummary']?.toString() ?? '',
      decisionNote: j['decisionNote']?.toString() ?? '',
      unresolved: ((j['unresolved'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      diffCounts: counts.map(
        (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
      ),
      diffSections: sections.map((k, v) {
        final change = (v as Map?)?['change']?.toString() ?? '';
        return MapEntry(k.toString(), change);
      }),
      committedByName: j['committedByName'] as String?,
    );
  }
}

class ReadinessGap {
  ReadinessGap({
    required this.section,
    required this.priority,
    required this.reason,
  });

  final String section;
  final String priority;
  final String reason;
}

class AudienceReadiness {
  AudienceReadiness({
    required this.audience,
    required this.ready,
    required this.gaps,
    required this.carryIntoCommit,
  });

  final String audience;
  final bool ready;
  final List<ReadinessGap> gaps;
  final List<String> carryIntoCommit;

  factory AudienceReadiness.fromJson(String audience, Map<String, dynamic> j) =>
      AudienceReadiness(
        audience: audience,
        ready: j['ready'] as bool? ?? false,
        gaps: ((j['gaps'] as List?) ?? const [])
            .map(
              (e) => ReadinessGap(
                section: (e as Map)['section']?.toString() ?? '',
                priority: e['priority']?.toString() ?? '',
                reason: e['reason']?.toString() ?? '',
              ),
            )
            .toList(),
        carryIntoCommit: ((j['carryIntoCommit'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

class PrdReadiness {
  PrdReadiness({required this.audiences});

  final Map<String, AudienceReadiness> audiences;

  factory PrdReadiness.fromJson(Map<String, dynamic> j) => PrdReadiness(
    audiences: ((j['audiences'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(
        k.toString(),
        AudienceReadiness.fromJson(k.toString(), v as Map<String, dynamic>),
      ),
    ),
  );
}
