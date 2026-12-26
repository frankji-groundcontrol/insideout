import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/workspace/workspace_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:provider/provider.dart';

// FEAT-01/FEAT-02 behavioral coverage for the board: quiet badge, the
// latest-update line (kind, one-line content, relative time), and the
// status label — replacing substring-grepping with rendered-output
// assertions (CQ-02 pattern).
class _FakeApi extends ApiClient {
  _FakeApi({this.onCreateProject, this.onUpdateWorkspace})
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  void Function(String title)? onCreateProject;
  void Function(String id, String title, String description)? onUpdateWorkspace;

  /// The workspace title as the "server" holds it, so a rename is observable
  /// on the board after the reload.
  String wsTitle = 'Board Test WS';

  @override
  Future<Workspace> getWorkspace(String id) async => Workspace.fromJson({
    'id': 'ws1',
    'title': wsTitle,
    'description': '',
    'code': 'CODE12',
    'status': 'active',
    'memberCount': 2,
    'myRole': 'admin',
    'canEdit': true,
    'canDelete': true,
    'createdAt': '2026-01-01T00:00:00Z',
  });

  @override
  Future<Project> createProject(
    String workspaceId,
    String title,
    String description,
  ) async {
    onCreateProject?.call(title);
    return Project.fromJson({
      'id': 'p-new',
      'workspaceId': workspaceId,
      'title': title,
      'description': description,
      'status': 'planning',
      'repoUrl': '',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'flagged': false,
    });
  }

  @override
  Future<Workspace> updateWorkspace(
    String id, {
    required String title,
    required String description,
    String? coverUrl,
  }) async {
    onUpdateWorkspace?.call(id, title, description);
    wsTitle = title;
    return getWorkspace(id);
  }

  @override
  Future<List<Project>> listProjects(String workspaceId) async => [
    Project.fromJson({
      'id': 'p1',
      'workspaceId': 'ws1',
      'title': 'Quiet Project',
      'description': '',
      'status': 'active',
      'repoUrl': '',
      'createdAt': '2026-09-01T00:00:00Z',
      'flagged': true,
      'latestUpdateKind': 'progress',
      'latestUpdateContent': 'shipped the invitation flow',
      'latestUpdateAuthor': 'Olive',
      'latestUpdateAt': DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 3))
          .toIso8601String(),
    }),
    Project.fromJson({
      'id': 'p2',
      'workspaceId': 'ws1',
      'title': 'Fresh Project',
      'description': '',
      'status': 'planning',
      'repoUrl': '',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'flagged': false,
    }),
  ];
}

class _ClosedApi extends _FakeApi {
  @override
  Future<Workspace> getWorkspace(String id) async =>
      throw ApiException('not found', status: 404, code: 'not_found');
}

Future<void> _pumpDesktop(WidgetTester tester, Session session) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1400, 900);
  addTearDown(tester.view.reset);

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
      child: const MaterialApp(home: WorkspacePage(id: 'ws1')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('board cards show the quiet badge and the latest update line', (
    tester,
  ) async {
    final session = Session();
    session.ready = true;
    session.api = _FakeApi();
    await _pumpDesktop(tester, session);

    // Both projects render with their status label.
    expect(find.text('Quiet Project'), findsOneWidget);
    expect(find.text('Fresh Project'), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);

    // The flagged project carries the quiet badge; the fresh one does not.
    expect(find.text('gone quiet'), findsOneWidget);

    // The latest update line: kind tag (uppercase micro tag), content,
    // relative time.
    expect(find.text('PROGRESS'), findsOneWidget);
    expect(find.text('Olive · shipped the invitation flow'), findsOneWidget);
    expect(find.text('3d ago'), findsOneWidget);

    // A board refresh affordance exists (FEAT-02: nothing refreshed before).
    expect(find.byType(RefreshIndicator), findsOneWidget);
  });

  // tea12: "not found" also stands for "not yours", and names the next step.
  testWidgets('a closed workspace says how to get in', (tester) async {
    final session = Session()
      ..ready = true
      ..api = _ClosedApi();
    await _pumpDesktop(tester, session);
    expect(find.text('You cannot open this workspace'), findsOneWidget);
    expect(find.textContaining('ask someone in it for its code'), findsOne);
  });

  // 4.1: a failing create must surface the localized error and leave the
  // board untouched instead of navigating or silently closing.
  testWidgets('failed project create keeps the dialog and says why', (
    tester,
  ) async {
    final session = Session();
    session.ready = true;
    session.api = _FakeApi(
      onCreateProject: (_) => throw ApiException('boom', status: 500),
    );
    await _pumpDesktop(tester, session);

    expect(find.byTooltip('New project'), findsNothing);
    await tester.tap(find.text('New project'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Failing Project');
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    // The dialog stays, with the reason and the name still in it.
    final dialog = find.byType(Dialog);
    expect(
      find.descendant(
        of: dialog,
        matching: find.text('Server hiccup — try again'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: dialog, matching: find.text('Failing Project')),
      findsOneWidget,
    );
  });

  // CQ-02: workspace rename used to be guarded only by a substring grep —
  // assert the board's edit dialog really calls updateWorkspace with the
  // edited name, and the painted title follows the reload.
  testWidgets('the edit dialog renames the workspace through updateWorkspace', (
    tester,
  ) async {
    String? savedId;
    String? savedTitle;
    String? savedDescription;
    final session = Session();
    session.ready = true;
    session.api = _FakeApi(
      onUpdateWorkspace: (id, title, description) {
        savedId = id;
        savedTitle = title;
        savedDescription = description;
      },
    );
    await _pumpDesktop(tester, session);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final dialogTitle = find
        .descendant(of: find.byType(Dialog), matching: find.byType(TextField))
        .first;
    expect(
      tester.widget<TextField>(dialogTitle).controller!.text,
      'Board Test WS',
    );
    await tester.enterText(dialogTitle, 'Renamed Board');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(savedId, 'ws1');
    expect(savedTitle, 'Renamed Board');
    expect(savedDescription, '');
    expect(find.text('Renamed Board'), findsOneWidget);
  });

  // N1: with the dock mounted (signed-in chrome) the quick-capture FAB
  // floats over the list's bottom-right; the reserved bottom inset must
  // keep the end of the page (the controls; projects come first on a phone)
  // fully clear of it at max scroll.
  testWidgets(
    'the end of the board clears the quick-capture FAB at max scroll',
    (tester) async {
      final session = Session()
        ..ready = true
        ..api = _FakeApi()
        ..user = UserProfile(
          id: 'u1',
          email: 'a@b.c',
          username: 'tester',
          bio: '',
          keywords: const [],
        );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 700);
      addTearDown(tester.view.reset);

      final router = GoRouter(
        initialLocation: '/workspace/ws1',
        routes: [
          GoRoute(
            path: '/workspace/:id',
            builder: (_, s) => WorkspacePage(id: s.pathParameters['id']!),
          ),
          GoRoute(path: '/dashboard', builder: (_, _) => const Scaffold()),
        ],
      );
      addTearDown(router.dispose);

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

      expect(find.text('New project'), findsNothing);
      expect(tester.getTopLeft(find.text('Quiet Project')).dy, lessThan(250));
      // Scroll to the absolute bottom of the board.
      await tester.drag(find.byType(ListView), const Offset(0, -4000));
      await tester.pumpAndSettle();

      final cardRect = tester.getRect(find.widgetWithText(BlockButton, 'Edit'));
      final fabRect = tester.getRect(find.byTooltip('New project'));
      expect(
        cardRect.bottom,
        lessThanOrEqualTo(fabRect.top),
        reason: 'the last control must never slide under the quick-capture FAB',
      );
    },
  );

  // USER-15: the invite card showed only the bare code. Nothing said a
  // teammate needs an account first, or that on an invitation-only install a
  // site admin mints the invitation under Profile > Admin.
  for (final (locale, hint) in [
    (
      'en-US',
      'Teammates need an InsideOut account first. If sign-up is invitation-only, an admin can create a site invitation under Profile > Admin.',
    ),
    ('zh-CN', '队友需要先有 InsideOut 账号。若注册仅限邀请，管理员可在「个人资料 > 管理」中创建站点邀请。'),
  ]) {
    testWidgets('the invite card says teammates need an account ($locale)', (
      tester,
    ) async {
      final session = Session();
      session.ready = true;
      session.api = _FakeApi();
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider(
              create: (_) =>
                  Appearance(store: MemorySettingsStore(), locale: locale),
            ),
            ChangeNotifierProvider(create: (_) => LoopFocus()),
          ],
          child: const MaterialApp(home: WorkspacePage(id: 'ws1')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(hint), findsOneWidget);
    });
  }
}
