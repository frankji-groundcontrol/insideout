import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/project/project_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';
import '_project_model_helpers.dart';

/// A recording fake behind the project page.
class FlowsApi extends ApiClient {
  FlowsApi()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  final calls = <String>[];
  var loads = 0;
  var offline = false;

  /// The person was taken out of the project while its page is open.
  var closed = false;

  // The signed-in u1 is a workspace admin: every project control shows.
  @override
  Future<List<WorkspaceMember>> listMembers(String id) async => [
    WorkspaceMember(userId: 'u1', username: 'u1', email: '', role: 'admin'),
  ];

  @override
  Future<ProjectDetail> getProject(String id) async {
    loads++;
    if (closed) throw ApiException('gone', status: 404, code: 'not_found');
    return projectDetail({
      'id': id,
      'workspaceId': 'ws1',
      'title': 'Flows',
      'description': 'old desc',
      'status': 'active',
      'repoUrl': '',
      'ownerId': 'u1',
      'canWritePlan': true,
      'updates': [
        {
          'id': 'up1',
          'kind': 'note',
          'content': 'shipped the flow',
          'createdAt': '2026-10-01T00:00:00Z',
          'authorId': 'u1',
          'authorName': 'Olive',
        },
      ],
    });
  }

  @override
  Future<List<RoadmapNode>> listRoadmap(String projectId) async => [
    for (final id in ['n1', 'n2'])
      RoadmapNode(
        id: id,
        projectId: projectId,
        title: id,
        description: '',
        status: 'pending',
        position: 0,
      ),
  ];

  @override
  Future<Project> updateProject(
    String id, {
    required String title,
    required String description,
    required String status,
    String? ownerId,
  }) async {
    calls.add('updateProject:$id:$title:$description:$status:$ownerId');
    return Project.fromJson({
      'id': id,
      'workspaceId': 'ws1',
      'title': title,
      'description': description,
      'status': status,
      'repoUrl': '',
      'createdAt': '2026-10-01T00:00:00Z',
      'flagged': false,
    });
  }

  @override
  Future<void> deleteProject(String id) async {
    if (offline) throw ApiException('down', status: 500);
    calls.add('deleteProject:$id');
  }

  @override
  Future<void> addUpdate(String projectId, String kind, String content) async {
    if (offline) throw ApiException('down', status: 500);
    if (closed) throw ApiException('gone', status: 404, code: 'not_found');
    calls.add('addUpdate:$projectId:$kind:$content');
  }

  @override
  Future<void> editUpdate(String updateId, String content) async =>
      calls.add('editUpdate:$updateId:$content');

  @override
  Future<void> removeUpdate(String updateId) async =>
      calls.add('removeUpdate:$updateId');

  @override
  Future<Project> setRepo(String projectId, String repoUrl) async {
    calls.add('setRepo:$projectId:$repoUrl');
    return Project.fromJson({
      'id': projectId,
      'workspaceId': 'ws1',
      'title': 'Flows',
      'description': '',
      'status': 'active',
      'repoUrl': repoUrl,
      'createdAt': '2026-10-01T00:00:00Z',
      'flagged': false,
    });
  }

  @override
  Future<Map<String, dynamic>> syncGithub(String projectId) async {
    calls.add('syncGithub:$projectId');
    return {'added': 3};
  }
}

Future<FlowsApi> pumpFlows(WidgetTester tester, {String me = 'u1'}) async {
  final api = FlowsApi();
  final session = Session()
    ..ready = true
    ..api = api
    ..user = UserProfile(
      id: me,
      email: '',
      username: 'u1',
      bio: '',
      keywords: const [],
    );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const ProjectPage(id: 'p1'),
      ),
      GoRoute(
        path: '/workspace/:id',
        builder: (_, state) => Text('workspace ${state.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/projects/:id/roadmap',
        builder: (_, state) => Text('roadmap ${state.pathParameters['id']}'),
      ),
    ],
  );
  await tester.binding.setSurfaceSize(const Size(1400, 1200));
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
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Finder inDialog(Finder finder) =>
    find.descendant(of: find.byType(Dialog), matching: finder);
