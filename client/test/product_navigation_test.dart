import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/features/project/roadmap_page.dart';
import 'package:insideout/router.dart';

void main() {
  testWidgets('a link into a task opens the requested view and coach prompt', (
    tester,
  ) async {
    final resolve = await _resolvePages(tester);
    final page =
        await resolve('/projects/alpha/roadmap/child?view=bands&ask=commit')
            as RoadmapPage;
    expect(page.projectId, 'alpha');
    expect(page.rootId, 'child');
    expect(page.view, 'bands');
    expect(page.ask, 'commit');
  });

  testWidgets('switching records cannot reuse the previous record’s state', (
    tester,
  ) async {
    final resolve = await _resolvePages(tester);
    for (final pattern in productRoutePaths.where((p) => p.contains(':id'))) {
      final path = pattern.replaceAll(':nodeId', 'task');
      final first = await resolve(path.replaceAll(':id', 'alpha'));
      final second = await resolve(path.replaceAll(':id', 'beta'));
      expect(Widget.canUpdate(first, second), isFalse, reason: pattern);
    }
  });
}

// Exercise the real path matching and page builders without mounting pages
// that need a live session. Flutter uses canUpdate to decide state retention.
Future<Future<Widget> Function(String)> _resolvePages(
  WidgetTester tester,
) async {
  late Widget page;
  final router = GoRouter(
    routes: [
      for (final route in productRouteBuilders.entries)
        GoRoute(
          path: route.key,
          builder: (context, state) {
            page = route.value(context, state);
            return const SizedBox.shrink();
          },
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    WidgetsApp.router(color: const Color(0x00000000), routerConfig: router),
  );
  return (path) async {
    router.go(path);
    await tester.pumpAndSettle();
    return page;
  };
}
