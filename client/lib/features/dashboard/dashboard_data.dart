import '../../api/client.dart';
import '../../api/models.dart';

enum HistoryKind { update, prd, idea }

/// One timestamped row in the dashboard's recent history feed.
class DashboardHistoryItem {
  const DashboardHistoryItem({
    required this.kind,
    required this.id,
    required this.workspaceId,
    required this.workspaceTitle,
    required this.title,
    required this.detail,
    required this.status,
    required this.timestamp,
    this.author = '',
  });

  final HistoryKind kind;
  final String id;
  final String workspaceId;
  final String workspaceTitle;
  final String title;
  final String detail;
  final String status;
  final String timestamp;

  /// Who wrote the update in [detail]; '' when it is not one.
  final String author;
}

class WorkspaceStats {
  const WorkspaceStats({
    this.ideaCount = 0,
    this.prdCount = 0,
    this.projectCount = 0,
    this.quietCount = 0,
  });

  final int ideaCount;
  final int prdCount;
  final int projectCount;
  final int quietCount;
}

/// Real cross-workspace snapshot powering the dashboard summary, Start here
/// guidance, recent history timeline, and per-workspace counts.
class DashboardSummary {
  const DashboardSummary({
    this.ideaCount = 0,
    this.prdCount = 0,
    this.projectCount = 0,
    this.attentionCount = 0,
    this.history = const [],
    this.byWorkspace = const {},
    this.latestPrd,
    this.latestOpenIdea,
    this.quietProject,
    this.loaded = false,
  });

  factory DashboardSummary.empty({bool loaded = true}) =>
      DashboardSummary(loaded: loaded);

  final int ideaCount;
  final int prdCount;
  final int projectCount;
  final int attentionCount;
  final List<DashboardHistoryItem> history;
  final Map<String, WorkspaceStats> byWorkspace;
  final DashboardHistoryItem? latestPrd;
  final DashboardHistoryItem? latestOpenIdea;
  final Project? quietProject;
  final bool loaded;

  DashboardSummary withPressedRoots(int pressedRootCount) => DashboardSummary(
    ideaCount: ideaCount,
    prdCount: prdCount,
    projectCount: projectCount,
    attentionCount: _quietCount + pressedRootCount,
    history: history,
    byWorkspace: byWorkspace,
    latestPrd: latestPrd,
    latestOpenIdea: latestOpenIdea,
    quietProject: quietProject,
    loaded: loaded,
  );

  int get _quietCount =>
      byWorkspace.values.fold(0, (sum, ws) => sum + ws.quietCount);

  factory DashboardSummary.fromRaw({
    required List<Workspace> workspaces,
    required Map<String, List<Project>> projectsByWorkspace,
    required Map<String, List<WorkspacePrd>> prdsByWorkspace,
    required Map<String, List<Idea>> ideasByWorkspace,
    int pressedRootCount = 0,
    int maxHistory = 8,
  }) {
    final byWs = <String, WorkspaceStats>{};
    final items = <DashboardHistoryItem>[];
    var ideas = 0;
    var prds = 0;
    var projects = 0;
    var quiet = 0;
    Project? firstQuiet;
    DashboardHistoryItem? newestPrd;
    DashboardHistoryItem? newestIdea;

    for (final ws in workspaces) {
      final wsProjects = projectsByWorkspace[ws.id] ?? const <Project>[];
      final wsPrds = prdsByWorkspace[ws.id] ?? const <WorkspacePrd>[];
      final wsIdeas = ideasByWorkspace[ws.id] ?? const <Idea>[];
      final wsQuiet = wsProjects
          .where((p) => p.flagged && p.access != 'none')
          .toList();
      if (firstQuiet == null && wsQuiet.isNotEmpty) firstQuiet = wsQuiet.first;

      ideas += wsIdeas.length;
      prds += wsPrds.length;
      projects += wsProjects.length;
      quiet += wsQuiet.length;
      byWs[ws.id] = WorkspaceStats(
        ideaCount: wsIdeas.length,
        prdCount: wsPrds.length,
        projectCount: wsProjects.length,
        quietCount: wsQuiet.length,
      );

      for (final p in wsProjects) {
        if (p.access == 'none') continue; // closed to the reader
        final at = p.latestUpdateAt ?? p.createdAt;
        items.add(
          DashboardHistoryItem(
            kind: HistoryKind.update,
            id: p.id,
            workspaceId: ws.id,
            workspaceTitle: ws.title,
            title: p.title,
            detail: p.latestUpdateContent ?? p.description,
            status: p.flagged ? 'quiet' : p.status,
            timestamp: at,
            author: p.latestUpdateAuthor,
          ),
        );
      }
      for (final prd in wsPrds) {
        final item = DashboardHistoryItem(
          kind: HistoryKind.prd,
          id: prd.id,
          workspaceId: ws.id,
          workspaceTitle: ws.title,
          title: prd.title,
          detail: prd.authorName,
          status: prd.status,
          timestamp: prd.updatedAt,
        );
        items.add(item);
        if (newestPrd == null ||
            _parseMs(item.timestamp) > _parseMs(newestPrd.timestamp)) {
          newestPrd = item;
        }
      }
      for (final idea in wsIdeas) {
        final item = DashboardHistoryItem(
          kind: HistoryKind.idea,
          id: idea.id,
          workspaceId: ws.id,
          workspaceTitle: ws.title,
          title: idea.title,
          detail: idea.content,
          status: idea.status,
          timestamp: idea.createdAt,
        );
        items.add(item);
        final open = idea.status == 'inbox' || idea.status == 'refining';
        if (open &&
            (newestIdea == null ||
                _parseMs(item.timestamp) > _parseMs(newestIdea.timestamp))) {
          newestIdea = item;
        }
      }
    }

    items.sort(
      (a, b) => _parseMs(b.timestamp).compareTo(_parseMs(a.timestamp)),
    );
    return DashboardSummary(
      ideaCount: ideas,
      prdCount: prds,
      projectCount: projects,
      attentionCount: quiet + pressedRootCount,
      history: items.take(maxHistory).toList(),
      byWorkspace: byWs,
      latestPrd: newestPrd,
      latestOpenIdea: newestIdea,
      quietProject: firstQuiet,
      loaded: true,
    );
  }
}

int _parseMs(String raw) => DateTime.tryParse(raw)?.millisecondsSinceEpoch ?? 0;

/// Loads per-workspace projects, PRDs, and ideas in parallel. Individual read
/// failures degrade to empty lists so one error never hides the dashboard.
/// `GET /roadmap/mine` is owned once by `MyWorkSection` and folded in via
/// [DashboardSummary.withPressedRoots].
Future<DashboardSummary> loadDashboardSummary(
  ApiClient api,
  List<Workspace> workspaces,
) async {
  if (workspaces.isEmpty) return DashboardSummary.empty();
  final projectsByWs = <String, List<Project>>{};
  final prdsByWs = <String, List<WorkspacePrd>>{};
  final ideasByWs = <String, List<Idea>>{};

  await Future.wait([
    for (final ws in workspaces) ...[
      api
          .listProjects(ws.id)
          .then((list) => projectsByWs[ws.id] = list)
          .catchError((Object _) => projectsByWs[ws.id] = const <Project>[]),
      api
          .listWorkspacePrds(ws.id)
          .then((list) => prdsByWs[ws.id] = list)
          .catchError((Object _) => prdsByWs[ws.id] = const <WorkspacePrd>[]),
      api
          .listIdeas(ws.id)
          .then((list) => ideasByWs[ws.id] = list)
          .catchError((Object _) => ideasByWs[ws.id] = const <Idea>[]),
    ],
  ]);

  return DashboardSummary.fromRaw(
    workspaces: workspaces,
    projectsByWorkspace: projectsByWs,
    prdsByWorkspace: prdsByWs,
    ideasByWorkspace: ideasByWs,
  );
}
