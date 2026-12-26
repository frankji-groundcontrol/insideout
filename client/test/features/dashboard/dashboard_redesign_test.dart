import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/dashboard/dashboard_data.dart';
import 'package:insideout/features/dashboard/home_field.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

Workspace _ws(String id, String title) => Workspace.fromJson({
  'id': id,
  'title': title,
  'description': '',
  'code': 'CODE$id',
  'status': 'active',
  'memberCount': 2,
  'myRole': 'admin',
  'createdAt': '2026-11-01T00:00:00Z',
});

Future<void> _pumpHome(
  WidgetTester tester, {
  required List<Workspace> workspaces,
  required DashboardSummary summary,
  String locale = 'en-US',
  Size size = const Size(1280, 1200),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Appearance(store: MemorySettingsStore(), locale: locale),
      child: MaterialApp(
        home: Scaffold(
          body: HomeField(
            workspaces: workspaces,
            summary: summary,
            onCreate: () {},
            onJoin: () {},
            onOpen: (_) {},
            onOpenIdeas: (_) {},
            onOpenPrd: (_) {},
            onOpenProject: (_) {},
            onCapture: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final ws = _ws('ws1', 'Product Lab');
  final populated = DashboardSummary.fromRaw(
    workspaces: [ws],
    projectsByWorkspace: {
      'ws1': [
        Project(
          id: 'p1',
          workspaceId: 'ws1',
          title: 'Sync Engine',
          description: '',
          status: 'active',
          repoUrl: '',
          createdAt: '2026-12-20T00:00:00Z',
          flagged: true,
          latestUpdateKind: 'progress',
          latestUpdateContent: 'Shipped retry queue',
          latestUpdateAt: '2026-12-25T08:00:00Z',
        ),
      ],
    },
    prdsByWorkspace: {
      'ws1': [
        WorkspacePrd(
          id: 'prd1',
          title: 'Offline Spec',
          status: 'draft',
          authorName: 'Demo',
          updatedAt: '2026-12-24T12:00:00Z',
        ),
      ],
    },
    ideasByWorkspace: {
      'ws1': [
        Idea(
          id: 'i1',
          workspaceId: 'ws1',
          title: 'Voice notes',
          content: '',
          status: 'inbox',
          createdAt: '2026-12-23T10:00:00Z',
        ),
      ],
    },
    pressedRootCount: 1,
  );

  test('a project closed to the reader stays out of the history', () {
    final closed = Project.fromJson({
      'id': 'p2',
      'workspaceId': 'ws1',
      'title': 'Closed',
      'access': 'none',
      'status': '',
      'flagged': true,
      'createdAt': '2026-12-26T00:00:00Z',
    });
    final summary = DashboardSummary.fromRaw(
      workspaces: [ws],
      projectsByWorkspace: {
        'ws1': [closed],
      },
      prdsByWorkspace: const {},
      ideasByWorkspace: const {},
    );
    expect(summary.projectCount, 1);
    expect(summary.history, isEmpty);
    expect(summary.quietProject, isNull);
  });

  testWidgets('shows live summary counts, Start here, and sorted history', (
    tester,
  ) async {
    await _pumpHome(tester, workspaces: [ws], summary: populated);

    // Static poster card is gone.
    expect(find.textContaining('CHAPTER 03'), findsNothing);

    // Summary strip shows real counts across the workspace.
    expect(find.text('Ideas'), findsWidgets);
    expect(find.text('PRDs'), findsWidgets);
    expect(find.text('Projects'), findsWidgets);
    expect(find.text('Needs attention'), findsOneWidget);

    // Start here card gives concrete next guidance.
    expect(find.text('START HERE'), findsOneWidget);

    // Recent history merges update, PRD, and idea newest-first.
    expect(find.text('RECENT HISTORY'), findsOneWidget);
    final updateY = tester.getTopLeft(find.text('Sync Engine')).dy;
    final prdY = tester.getTopLeft(find.text('Offline Spec')).dy;
    final ideaY = tester.getTopLeft(find.text('Voice notes')).dy;
    expect(updateY, lessThan(prdY));
    expect(prdY, lessThan(ideaY));
  });

  testWidgets('many workspaces leave Create, Join and the history in sight', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      workspaces: [for (var i = 0; i < 8; i++) _ws('w$i', 'Team $i')],
      summary: populated,
      size: const Size(1440, 900),
    );
    final start = tester.getRect(find.text('START HERE'));
    final history = tester.getRect(find.text('RECENT HISTORY'));
    expect(history.left, start.left);
    for (final text in ['RECENT HISTORY', 'Create a workspace']) {
      expect(tester.getRect(find.text(text)).bottom, lessThan(900));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the history keeps no room for the bottom bar', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 120);
    await _pumpHome(tester, workspaces: [ws], summary: populated);
    final oldest = find.text('Voice notes');
    final list = find.ancestor(of: oldest, matching: find.byType(ListView));
    expect(
      tester.getRect(list.first).bottom - tester.getRect(oldest).bottom,
      lessThan(60),
    );
  });

  testWidgets('guides an empty workspace user to capture their first idea', (
    tester,
  ) async {
    final empty = DashboardSummary.empty();
    await _pumpHome(tester, workspaces: [ws], summary: empty);

    expect(find.text('Capture your first idea'), findsOneWidget);
    expect(find.text('No work history yet'), findsOneWidget);
  });

  testWidgets('renders cleanly in zh-CN on phone width without overflow', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      workspaces: [ws],
      summary: populated,
      locale: 'zh-CN',
      size: const Size(420, 1400),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('从这里开始'), findsOneWidget);
    expect(find.text('最近记录'), findsOneWidget);
    expect(find.text('需要关注'), findsOneWidget);
  });
}
