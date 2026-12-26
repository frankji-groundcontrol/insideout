import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/project/project_leaf_evidence.dart';
import 'package:insideout/features/project/project_page.dart';
import 'package:insideout/features/workspace/workspace_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';
import 'features/project/_project_model_helpers.dart';

class _BoardApi extends ApiClient {
  _BoardApi({
    this.nodes = const [],
    this.evidence = const [],
    this.listRoadmapError = false,
  }) : super(
         baseUrl: 'http://127.0.0.1:9/api/v1',
         readAccess: () async => null,
         readRefresh: () async => null,
         writeTokens: (a, r) async {},
         clearTokens: () async {},
       );

  final List<RoadmapNode> nodes;
  final List<Map<String, dynamic>> evidence;
  final bool listRoadmapError;

  @override
  Future<Workspace> getWorkspace(String id) async => Workspace(
    id: id,
    title: 'Gap WS',
    description: '',
    code: 'GAP1',
    status: 'active',
    memberCount: 2,
    myRole: 'owner',
    createdAt: '2026-10-05T00:00:00Z',
  );

  @override
  Future<List<Project>> listProjects(String workspaceId) async => [
    Project(
      id: 'p1',
      workspaceId: workspaceId,
      title: 'Board project',
      description: '',
      status: 'active',
      repoUrl: '',
      createdAt: '2026-10-05T00:00:00Z',
      flagged: false,
    ),
  ];

  @override
  Future<RoadmapProgress> roadmapProgress(String projectId) async =>
      RoadmapProgress(
        now: [
          ProgressItem(id: 'a', title: 'One in motion', status: 'in_progress'),
        ],
        needsDeadline: const [],
        next: const [],
        doneCount: 2,
      );

  @override
  Future<ProjectDetail> getProject(String id) async => projectDetail({
    'id': id,
    'workspaceId': 'ws-1',
    'title': 'Evidence Page Test',
    'description': '',
    'status': 'active',
    'repoUrl': '',
    'ownerId': 'u1',
    'updates': const <Map<String, dynamic>>[],
  });

  @override
  Future<List<RoadmapNode>> listRoadmap(String projectId) async {
    if (listRoadmapError) throw ApiException('boom', status: 500);
    return nodes;
  }

  @override
  Future<List<NodeEvidence>> listNodeEvidence(String nodeId) async =>
      evidence.map(evidenceRow).toList();
}

Future<void> _pump(WidgetTester tester, Widget child, ApiClient api) async {
  final session = Session()
    ..ready = true
    ..api = api;
  await tester.binding.setSurfaceSize(const Size(1400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
        ChangeNotifierProvider(create: (_) => LoopFocus()),
      ],
      child: MaterialApp(home: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the workspace board answers where each project stands', (
    tester,
  ) async {
    await _pump(tester, WorkspacePage(id: 'ws-1'), _BoardApi());
    expect(find.text('Board project'), findsOneWidget);
    expect(find.text('Now 1 · Done 2'), findsOneWidget);
  });

  testWidgets('the Evidence screen lists what finished work produced', (
    tester,
  ) async {
    await _pump(
      tester,
      ProjectPage(id: 'p1'),
      _BoardApi(
        nodes: [
          RoadmapNode(
            id: 'root',
            projectId: 'p1',
            parentId: null,
            title: 'Milestone',
            description: '',
            status: 'in_progress',
            position: 0,
          ),
          RoadmapNode(
            id: 'leaf',
            projectId: 'p1',
            parentId: 'root',
            title: 'Wire the flow',
            description: '',
            status: 'done',
            position: 0,
          ),
        ],
        evidence: [
          {
            'id': 'e1',
            'nodeId': 'leaf',
            'kind': 'commit',
            'detail': 'merged #12 — healthz wiring',
            'sourceUrl': '',
            'createdAt': '2026-10-05T00:00:00Z',
          },
        ],
      ),
    );
    expect(find.text('Done, with its evidence'), findsOneWidget);
    expect(find.text('Wire the flow'), findsOneWidget);
    expect(find.textContaining('merged #12 — healthz wiring'), findsOneWidget);
  });

  testWidgets('a failed evidence load says so instead of showing nothing', (
    tester,
  ) async {
    await _pump(
      tester,
      ProjectPage(id: 'p1'),
      _BoardApi(listRoadmapError: true),
    );
    // Localized, not the raw server text.
    expect(find.textContaining('Server hiccup'), findsOneWidget);
    expect(find.textContaining('boom'), findsNothing);
  });

  testWidgets('finished work loads in batches and keeps earlier evidence', (
    tester,
  ) async {
    RoadmapNode leaf(int i) => RoadmapNode(
      id: 'leaf$i',
      projectId: 'p1',
      parentId: i == 7 ? null : 'root',
      title: 'Finished step $i',
      description: '',
      status: i == 7 ? 'validated' : 'done',
      position: i,
    );
    await _pump(
      tester,
      ProjectPage(id: 'p1'),
      _BoardApi(
        nodes: [
          RoadmapNode(
            id: 'root',
            projectId: 'p1',
            parentId: null,
            title: 'Milestone',
            description: '',
            status: 'in_progress',
            position: 0,
          ),
          for (var i = 1; i <= 7; i++) leaf(i),
        ],
        evidence: [
          {'kind': 'commit', 'detail': 'merged', 'sourceUrl': ''},
        ],
      ),
    );
    expect(find.textContaining('Finished step'), findsNWidgets(5));
    final cards = find.byType(LeafEvidenceCard);
    final first = tester.getRect(cards.at(0));
    final second = tester.getRect(cards.at(1));
    expect(second.top, first.top);
    expect(second.left, greaterThan(first.right));
    expect(second.width, first.width);
    expect(first.width, greaterThan(450));
    final more = find.text('Show more evidence (2 left)');
    expect(more, findsOneWidget);
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(more).label, 'Show more evidence (2 left)');
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.textContaining('Finished step'), findsNWidgets(7));
    expect(find.text('Finished step 7'), findsOneWidget);
    expect(find.textContaining('Show more evidence'), findsNothing);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpAndSettle();
    final phone = tester.getRect(cards.first);
    expect(phone.width, greaterThan(300));
    expect(tester.getRect(cards.at(1)).top, greaterThan(phone.bottom));
  });
}
