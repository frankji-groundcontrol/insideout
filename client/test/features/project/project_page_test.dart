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

// FEAT-03 behavioral coverage: agent proposals render a decision loop
// (Accept/Reject against the existing decision endpoint) instead of the
// generic edit/delete menu, which 403s for non-admins and never decides
// anything anyway.
class _FakeApi extends ApiClient {
  _FakeApi(this.updates, {this.onDecide, this.onSetRepo})
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  final List<Map<String, dynamic>> updates;
  final List<RoadmapNode> nodes = const [];
  void Function(String id, bool accept)? onDecide;
  void Function(String repo)? onSetRepo;
  final List<({String projectId, String title, String? parentId})> created = [];
  final List<({String id, bool accept, bool apply})> decisions = [];
  var roadmapReads = 0;

  @override
  Future<ProjectDetail> getProject(String id) async => projectDetail({
    'id': id,
    'workspaceId': 'ws1',
    'title': 'Evidence Page Test',
    'description': '',
    'status': 'active',
    'repoUrl': '',
    'ownerId': 'u1',
    'canWritePlan': true,
    'updates': updates,
  });

  @override
  Future<List<RoadmapNode>> listRoadmap(String projectId) async {
    roadmapReads++;
    return nodes;
  }

  @override
  Future<Project> setRepo(String projectId, String repoUrl) async {
    onSetRepo?.call(repoUrl);
    return Project.fromJson({
      'id': projectId,
      'workspaceId': 'ws1',
      'title': 'Evidence Page Test',
      'description': '',
      'status': 'active',
      'repoUrl': repoUrl,
      'createdAt': '2026-10-01T00:00:00Z',
      'flagged': false,
    });
  }

  @override
  Future<RoadmapNode> createRoadmapNode(
    String projectId,
    String title, {
    String? parentId,
  }) async {
    created.add((projectId: projectId, title: title, parentId: parentId));
    return RoadmapNode(
      id: 'node-${created.length}',
      projectId: projectId,
      title: title,
      description: '',
      status: 'pending',
      position: created.length,
      parentId: parentId,
    );
  }

  @override
  Future<Map<String, dynamic>> decideProposal(
    String updateId, {
    required bool accept,
    String reason = '',
    bool apply = true,
  }) async {
    decisions.add((id: updateId, accept: accept, apply: apply));
    onDecide?.call(updateId, accept);
    return {'decision': accept ? 'accepted' : 'rejected'};
  }
}

Map<String, dynamic> _update(
  String id,
  String kind, {
  List<Map<String, dynamic>>? items,
}) => {
  'id': id,
  'kind': kind,
  'content': kind == 'agent_proposal'
      ? 'Propose adding login throttling'
      : 'shipped the flow',
  'createdAt': '2026-10-01T00:00:00Z',
  'authorId': 'agent',
  'items': ?items,
};

Future<LoopFocus> _pump(WidgetTester tester, _FakeApi api) async {
  final session = Session();
  session.ready = true;
  session.api = api;
  session.user = UserProfile(
    id: 'agent', // wrote the notes, so has their menu
    email: '',
    username: 'agent',
    bio: '',
    keywords: const [],
  );
  final focus = LoopFocus();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const ProjectPage(id: 'p1'),
      ),
    ],
  );
  addTearDown(router.dispose);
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
        ChangeNotifierProvider.value(value: focus),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return focus;
}

void main() {
  testWidgets('agent proposal gets Accept/Reject; notes keep edit/delete', (
    tester,
  ) async {
    final decided = <String>[];
    final api = _FakeApi([
      _update('up1', 'agent_proposal'),
      _update('up2', 'note'),
    ], onDecide: (id, accept) => decided.add('$id:${accept ? 'y' : 'n'}'));
    await _pump(tester, api);

    expect(find.text('Propose adding login throttling'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);

    // The proposal carries no edit/delete menu (it would 403 and decide nothing).
    expect(
      find.byIcon(Icons.more_vert),
      findsOneWidget,
      reason: 'exactly one menu — the note\'s, not the proposal\'s',
    );

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(decided, ['up1:y']);
  });

  testWidgets('rejecting a proposal posts the rejected decision', (
    tester,
  ) async {
    final decided = <String>[];
    final api = _FakeApi([
      _update('up1', 'agent_proposal'),
    ], onDecide: (id, accept) => decided.add('$id:${accept ? 'y' : 'n'}'));
    await _pump(tester, api);

    await tester.ensureVisible(find.text('Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();
    expect(decided, ['up1:n']);
  });

  // rv4-FEAT-02: the server applies an accepted proposal's items inside the
  // decision's own transaction, exactly once. The feed used to re-create each
  // node itself after the decision, so a web accept doubled every node. It now
  // asks the server to apply (apply: true), creates no node of its own, and
  // re-reads the roadmap the server just changed.
  testWidgets('accepting a proposal leaves applying its items to the server', (
    tester,
  ) async {
    final api = _FakeApi([
      _update(
        'up1',
        'agent_proposal',
        items: [
          {'action': 'add_node', 'title': 'Login throttling', 'parentHint': ''},
        ],
      ),
    ]);
    await _pump(tester, api);
    final readsBefore = api.roadmapReads;

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    expect(api.decisions, [(id: 'up1', accept: true, apply: true)]);
    expect(api.created, isEmpty, reason: 'the server creates the nodes, once');
    expect(
      api.roadmapReads,
      readsBefore + 1,
      reason: 'the evidence list refreshes once after the decision',
    );
  });

  // 4.1: a failing repo save must show the localized error and keep the
  // typed value in the field, not swallow it.
  testWidgets('failed repo save shows the error and keeps the input', (
    tester,
  ) async {
    final api = _FakeApi(
      const [],
      onSetRepo: (_) => throw ApiException('boom', status: 500),
    );
    await _pump(tester, api);

    await tester.enterText(find.byType(TextField), 'owner/repo');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Under the field, where the address is corrected (pro22).
    expect(find.text('Server hiccup — try again'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'owner/repo',
    );
  });

  // rv4-FR-F03, F09, F16: a repo link the server refuses by code says what to
  // do about it, in the banner, not the status-level "bad request" / "changed
  // elsewhere - refresh".
  for (final (status, code, advice) in <(int, String, String)>[
    (
      400,
      'github_repo_not_visible',
      'GitHub cannot see that repository — install the InsideOut GitHub App on the repository, then link it again',
    ),
    (
      400,
      'github_repo_url_invalid',
      'Only GitHub repositories work: owner/repo or a github.com address',
    ),
    (
      409,
      'github_repo_already_linked',
      'That repository is already linked to another project',
    ),
  ]) {
    testWidgets('a repo save refused with $code shows its advice', (
      tester,
    ) async {
      final api = _FakeApi(
        const [],
        onSetRepo: (_) =>
            throw ApiException('server words', status: status, code: code),
      );
      await _pump(tester, api);

      await tester.enterText(find.byType(TextField), 'owner/repo');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text(advice), findsOneWidget);
    });
  }

  // 4.4 consumer: the dock's Evidence tap on this already-open page pulses
  // evidencePulse; the page scrolls its header into view and flashes it.
  testWidgets('evidence pulse scrolls to the header and flashes it once', (
    tester,
  ) async {
    final focus = await _pump(tester, _FakeApi(const []));

    BoxDecoration flashDecoration() =>
        tester
                .widget<AnimatedContainer>(
                  find.byKey(const ValueKey('evidence-pulse-flash')),
                )
                .decoration
            as BoxDecoration;
    Color borderColor() => (flashDecoration().border! as Border).top.color;

    // Rest: no flash border while the header is in view.
    expect(borderColor().a, 0);

    // Shrink the surface so the board overflows and can be scrolled away
    // from the evidence header.
    await tester.binding.setSurfaceSize(const Size(800, 500));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.pixels, greaterThan(0));

    // One pulse: the scrollable rides back to the top; once the header is
    // back in view (the ListView builds it lazily) the flash is on.
    focus.pulseEvidence();
    await tester.pump(const Duration(milliseconds: 400));
    expect(position.pixels, 0);
    expect(borderColor().a, greaterThan(0));

    // The flash fades out after its second and does not re-fire.
    await tester.pump(const Duration(milliseconds: 800));
    expect(borderColor().a, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(borderColor().a, 0);
    expect(tester.takeException(), isNull);
  });
}
