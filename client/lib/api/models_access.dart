/// A page someone can be let into, and its place in the API.
enum PageKind {
  project('projects'),
  prd('prds'),
  task('roadmap');

  const PageKind(this.path);

  final String path;
}

/// A level given on one page: view, edit or manage. [below]: on the pages
/// that follow it too.
typedef PageGrant = ({String level, bool below});

/// GET …/access: who can open a page.
class PageAccess {
  const PageAccess({
    required this.restricted,
    required this.open,
    required this.people,
  });

  /// Only the people listed open it: it does not follow the page above.
  final bool restricted;

  /// Everyone in the workspace can view it.
  final bool open;
  final List<PagePerson> people;

  factory PageAccess.fromJson(Map<String, dynamic> j) => PageAccess(
    restricted: j['restricted'] == true,
    open: j['open'] == true,
    people: [
      for (final p in (j['people'] as List?) ?? const [])
        PagePerson.fromJson(p as Map<String, dynamic>),
    ],
  );
}

class PagePerson {
  const PagePerson({
    required this.userId,
    required this.name,
    required this.level,
    required this.reason,
    this.sourceId,
    this.sourceTitle = '',
    this.grant,
  });

  final String userId;
  final String name;
  final String level;

  /// Why: workspace_owner, workspace_manager, project_owner, author,
  /// in_charge or grant, and the page that lies on.
  final String reason;
  final String? sourceId;
  final String sourceTitle;

  /// What was given on this very page: the part that can be changed here.
  final PageGrant? grant;

  factory PagePerson.fromJson(Map<String, dynamic> j) {
    final source = j['source'] as Map<String, dynamic>?;
    final grant = j['grant'] as Map<String, dynamic>?;
    return PagePerson(
      userId: j['userId'] as String,
      name: j['name'] as String,
      level: j['level'] as String,
      reason: j['reason'] as String,
      sourceId: source?['id'] as String?,
      sourceTitle: (source?['title'] as String?) ?? '',
      grant: grant == null
          ? null
          : (level: grant['level'] as String, below: grant['below'] == true),
    );
  }
}
