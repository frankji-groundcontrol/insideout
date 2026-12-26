import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/app.dart';
import 'package:insideout/chrome/app_nav_block.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

void main() {
  test('parentRouteFor resolves logical parents without router history', () {
    expect(parentRouteFor('/prd/p1/versions'), '/prd/p1');
    expect(parentRouteFor('/prd/p1/revisions'), '/prd/p1');
    expect(parentRouteFor('/prd/p1/view'), '/prd/p1');
    expect(parentRouteFor('/prd/p1/export'), '/prd/p1');
    expect(parentRouteFor('/prd/p1', workspaceId: 'ws1'), '/workspace/ws1');
    expect(parentRouteFor('/prd/p1'), '/dashboard');
    expect(parentRouteFor('/projects/pr1/roadmap/n1'), '/projects/pr1/roadmap');
    expect(parentRouteFor('/projects/pr1/roadmap'), '/projects/pr1');
    expect(
      parentRouteFor('/projects/pr1', workspaceId: 'ws1'),
      '/workspace/ws1',
    );
    expect(parentRouteFor('/workspace/ws1/ideas'), '/workspace/ws1');
    expect(parentRouteFor('/workspace/ws1/settings'), '/workspace/ws1');
    expect(parentRouteFor('/workspace/ws1'), '/dashboard');
    expect(parentRouteFor('/profile'), '/dashboard');
  });

  test('LoopFocus tells the dock after the build that seeded it', () async {
    final focus = LoopFocus();
    var calls = 0;
    focus.addListener(() => calls++);

    focus.rememberWorkspace('ws1');
    focus.rememberProject('pr1', workspaceId: 'ws1');
    expect(calls, 0, reason: 'a page may do this while it builds');
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);

    focus.rememberWorkspace('ws1');
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1, reason: 'nothing changed');
  });

  testWidgets('AppNavBlock hides on /dashboard and goes back on /prd/:id', (
    tester,
  ) async {
    final session = Session()
      ..ready = true
      ..user = null;
    // Mark signed in via user fixture through router directly.
    final focus = LoopFocus()..rememberWorkspace('ws1');
    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (_, _) => const AppScaffold(body: Text('Dash')),
        ),
        GoRoute(
          path: '/workspace/:id',
          builder: (_, s) =>
              AppScaffold(body: Text('WS ${s.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/prd/:id',
          builder: (_, s) =>
              AppScaffold(body: Text('PRD ${s.pathParameters['id']}')),
        ),
      ],
    );

    // Override isSignedIn by using a tiny fake Session subclass? Check directly
    // by testing AppNavBlock inside the router directly.
    final navRouter = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (_, _) => const Scaffold(
            body: Stack(children: [Text('Dash'), AppNavBlock()]),
          ),
        ),
        GoRoute(
          path: '/workspace/:id',
          builder: (_, s) => Scaffold(
            body: Stack(
              children: [
                Text('WS ${s.pathParameters['id']}'),
                const AppNavBlock(),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/prd/:id',
          builder: (_, s) => Scaffold(
            body: Stack(
              children: [
                Text('PRD ${s.pathParameters['id']}'),
                const AppNavBlock(),
              ],
            ),
          ),
        ),
      ],
    );
    router.dispose();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: focus),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          ),
        ],
        child: MaterialApp.router(
          theme: cobaltTheme(Cobalt.dark, brightness: Brightness.dark),
          routerConfig: navRouter,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_back), findsNothing);

    navRouter.go('/prd/p1');
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byIcon(Icons.home_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('WS ws1'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Dash'), findsOneWidget);
  });
}
