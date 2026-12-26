/// The PRD section a task comes from. The server sends it only to someone who
/// can open that PRD.
class PrdLink {
  const PrdLink({
    required this.prdId,
    required this.title,
    required this.section,
    this.changed = false,
  });

  final String prdId;
  final String title;
  final String section;

  /// A commit changed the section's text since the task was linked, or last
  /// checked.
  final bool changed;

  static PrdLink? maybe(Object? j) => j is Map<String, dynamic>
      ? PrdLink(
          prdId: j['prdId'] as String,
          title: (j['title'] as String?) ?? '',
          section: j['section'] as String,
          changed: (j['changed'] as bool?) ?? false,
        )
      : null;
}

/// The section's [text] as last committed, and as it was [before] when the
/// task was linked, if that differs (GET /roadmap/{nid}/prd).
class PrdLinkText {
  const PrdLinkText({required this.text, this.before});

  final String text;
  final String? before;

  factory PrdLinkText.fromJson(Map<String, dynamic> j) => PrdLinkText(
    text: (j['text'] as String?) ?? '',
    before: j['before'] as String?,
  );
}

/// A task linked to a PRD, for the PRD's own page (GET /prds/{id}/tasks).
class PrdTask {
  const PrdTask({
    required this.id,
    required this.projectId,
    required this.title,
    required this.status,
    required this.section,
    this.ownerName = '',
    this.changed = false,
  });

  final String id;
  final String projectId;
  final String title;
  final String status;
  final String section;
  final String ownerName;
  final bool changed;

  factory PrdTask.fromJson(Map<String, dynamic> j) => PrdTask(
    id: j['id'] as String,
    projectId: j['projectId'] as String,
    title: j['title'] as String,
    status: j['status'] as String,
    section: j['section'] as String,
    ownerName: (j['ownerName'] as String?) ?? '',
    changed: (j['changed'] as bool?) ?? false,
  );
}
