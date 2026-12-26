import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/router.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:insideout/theme/block_focus.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

/// The four pages behind a PRD, opened by their address: which PRD they are
/// about, where the dock leads from them, and what a history entry says.
class _FakeApi extends ApiClient {
  _FakeApi()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  bool closed = false;

  T _open<T>(T value) =>
      closed ? throw ApiException('PRD not found', status: 404) : value;

  @override
  Future<Prd> getPrd(String id) async => _open(
    Prd(
      id: id,
      workspaceId: 'ws1',
      projectId: 'proj1',
      title: 'Offline receipts',
      sections: const {'background': 'Signal drops'},
      status: 'draft',
      currentRevision: 6,
      updatedAt: '2026-10-01T00:00:00Z',
      authorId: 'me',
    ),
  );

  @override
  Future<List<PrdRevision>> listRevisions(String id) async => _open([
    for (final (n, note) in [
      (6, 'commit: Final'),
      (5, 'before the call'),
      (4, 'commit: Second pass'),
      (2, 'commit: First pass'),
    ])
      PrdRevision.fromJson({
        'id': 'r$n',
        'revision': n,
        'createdAt': '2026-10-0${n}T00:00:00Z',
        'createdByName': 'Mia Chen',
        'note': note,
        'sections': {'background': 'Text of $n'},
      }),
  ]);

  @override
  Future<List<PrdCommit>> listPrdCommits(String id) async => _open([
    for (final (n, name) in [
      (6, 'Final'),
      (4, 'Second pass'),
      (2, 'First pass'),
    ])
      PrdCommit.fromJson({
        'id': 'c$n',
        'revision': n,
        'name': name,
        'primaryAudience': 'decision',
        'createdAt': '2026-10-0${n}T00:00:00Z',
        'committedByName': 'Mia Chen',
        'changeSummary': 'Summary of $name',
        'unresolved': n == 6
            ? ['risks: x (carried as open question)']
            : const <String>[],
        'diff': {
          'counts': {'added': 1, 'changed': 1, 'removed': 0},
          'sections': {
            'goals': {'change': 'added'},
            'background': {'change': 'changed'},
          },
        },
      }),
  ]);

  @override
  Future<PrdReadiness> prdReadiness(String id) async => _open(
    PrdReadiness.fromJson({
      'audiences': {
        for (final a in ['decision', 'management', 'delivery', 'validation'])
          a: {
            'ready': a == 'decision',
            'gaps': const [],
            'carryIntoCommit': const [],
          },
      },
    }),
  );

  @override
  Future<Map<String, dynamic>> prdView(
    String id,
    String audience, {
    String? locale,
  }) async => _open({
    'title': 'Offline receipts',
    'projection': {'purpose': 'p', 'sections': const []},
    'readiness': {'gaps': const []},
  });

  @override
  Future<String> exportPrd(
    String id,
    String format, {
    String? audience,
    String? locale,
  }) async => _open('# Offline receipts');
}

Future<LoopFocus> _open(
  WidgetTester tester,
  String page, {
  bool closed = false,
  String locale = 'en-US',
  Size size = const Size(1440, 900),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final session = Session()
    ..ready = true
    ..user = UserProfile.fromJson({
      'id': 'me',
      'email': 'me@example.com',
      'username': 'Mia Chen',
    })
    ..api = (_FakeApi()..closed = closed);
  final focus = LoopFocus();
  final router = GoRouter(
    initialLocation: '/prd/p1/$page',
    routes: [
      for (final path in [
        '/prd/:id/revisions',
        '/prd/:id/versions',
        '/prd/:id/view',
        '/prd/:id/export',
      ])
        GoRoute(path: path, builder: productRouteBuilders[path]!),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: locale),
        ),
        ChangeNotifierProvider.value(value: focus),
      ],
      child: MaterialApp.router(
        theme: cobaltTheme(Cobalt.light, brightness: Brightness.light),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return focus;
}

void main() {
  for (final page in ['versions', 'revisions', 'view', 'export']) {
    testWidgets(
      '$page opened by its address names the PRD and wakes the dock',
      (tester) async {
        final focus = await _open(tester, page);
        expect(find.text('Offline receipts'), findsWidgets);
        expect((focus.workspaceId, focus.projectId), ('ws1', 'proj1'));
      },
    );

    testWidgets('$page of a PRD that is closed says so', (tester) async {
      await _open(tester, page, closed: true);
      expect(find.text('You cannot open this page'), findsOneWidget);
      expect(find.text('Decision'), findsNothing);
    });
  }

  testWidgets('a revision shows its note, its author and its date', (
    tester,
  ) async {
    await _open(tester, 'revisions');
    expect(find.text('Revision history'), findsOneWidget);
    expect(find.text('Committed version: First pass'), findsOneWidget);
    expect(find.text('before the call'), findsOneWidget);
    expect(find.text('Mia Chen · 2026-10-05'), findsOneWidget);
    expect(find.textContaining('commit: '), findsNothing);
  });

  testWidgets('a commit note follows the language', (tester) async {
    await _open(tester, 'revisions', locale: 'zh-CN');
    expect(find.text('已提交版本：First pass'), findsOneWidget);
  });

  testWidgets('Tab reaches the revisions and Enter opens one', (tester) async {
    await _open(tester, 'revisions');
    final row = find.ancestor(
      of: find.text('Revision 5'),
      matching: find.byType(BlockFocus),
    );
    bool ring() => tester
        .widgetList<CustomPaint>(
          find.descendant(of: row, matching: find.byType(CustomPaint)),
        )
        .any((p) => p.foregroundPainter is CobaltFocusRing);
    for (var i = 0; i < 30 && !ring(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(ring(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Text of 5'), findsOneWidget);
  });

  testWidgets('a version says when and by whom, and leads to its text', (
    tester,
  ) async {
    await _open(tester, 'versions');
    expect(find.text('Revision 6 · Mia Chen · 2026-10-06'), findsOneWidget);
    await tester.tap(find.text('Second pass'));
    await tester.pumpAndSettle();
    expect(find.text('Summary of Second pass'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('commit-text')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('commit-text')));
    await tester.pumpAndSettle();
    expect(find.text('Text of 4'), findsOneWidget);
  });

  testWidgets('readiness stands with the working version, not on the card', (
    tester,
  ) async {
    await _open(tester, 'versions');
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(
      top('Working version now'),
      lessThan(top('Ready for this audience')),
    );
    expect(top('Ready for this audience'), lessThan(top('Version 3 of 3')));
    // The newest of the two behind is the one closest to the front card.
    expect(top('First pass'), lessThan(top('Second pass')));
    expect(top('Second pass'), lessThan(top('Final')));
    // The same order of readers as on the Audience view.
    final readers = [
      for (final c in tester.widgetList<BlockChoice>(find.byType(BlockChoice)))
        c.label,
    ];
    expect(readers, ['Decision', 'Management', 'Delivery', 'Validation']);
  });
}
