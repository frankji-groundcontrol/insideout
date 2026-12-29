import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/project/roadmap_canvas.dart';

import '_roadmap_canvas_helpers.dart';
import '_roadmap_tree_helpers.dart';

// The Canvas view moves: drag pans, the wheel and the +/- block zoom between
// 0.3x and 2x, Fit shows the whole flow. It opens on a fit when that reads at
// 0.75x or more, else at 1x from the first column. A step opens as its own
// tree, on Progress; a leaf opens its detail.

double _scale(WidgetTester tester) => canvasMatrix(tester).getMaxScaleOnAxis();

Offset _shift(WidgetTester tester) {
  final t = canvasMatrix(tester).getTranslation();
  return Offset(t.x, t.y);
}

Rect _view(WidgetTester tester) =>
    tester.getRect(find.byType(InteractiveViewer));

const _long = 'Security review by an outside firm of every payment step';

Future<Rect> _titled(WidgetTester tester) async {
  await pumpCanvas(tester, [canvasNode(_long, null)]);
  return stepCard(tester, _long);
}

void main() {
  testWidgets('a flow that fits at 0.75x or more opens fitted and centred', (
    tester,
  ) async {
    await pumpCanvas(tester, canvasChain(3));
    expect(_scale(tester), inInclusiveRange(0.75, 1.0));
    final view = _view(tester);
    final first = stepCard(tester, 'S0');
    final last = stepCard(tester, 'S2');
    expect(first.left - view.left, closeTo(view.right - last.right, 2));
  });

  testWidgets('a long flow opens at 1x from its first column', (tester) async {
    await pumpCanvas(tester, canvasChain(12), size: const Size(800, 600));
    expect(_scale(tester), 1.0);
    final first = stepCard(tester, 'S0');
    expect(first.left - _view(tester).left, inInclusiveRange(8, 48));
  });

  testWidgets('dragging the background pans in both axes', (tester) async {
    await pumpCanvas(tester, canvasChain(12), size: const Size(800, 600));
    final before = _shift(tester);
    await tester.dragFrom(const Offset(400, 40), const Offset(-150, 60));
    await tester.pumpAndSettle();
    final moved = _shift(tester) - before;
    expect(moved.dx, lessThan(-100));
    expect(moved.dy, greaterThan(30));
  });

  testWidgets('the zoom block zooms within 0.1x and 2x, and Fit fits', (
    tester,
  ) async {
    await pumpCanvas(tester, canvasChain(6), size: const Size(800, 600));
    final zoomIn = find.byKey(const Key('roadmap-zoom-in'));
    final zoomOut = find.byKey(const Key('roadmap-zoom-out'));
    await tester.tap(zoomIn);
    await tester.pump();
    expect(_scale(tester), closeTo(1.25, 0.001));
    for (var i = 0; i < 8; i++) {
      await tester.tap(zoomIn);
    }
    await tester.pump();
    expect(_scale(tester), closeTo(2.0, 0.001));
    for (var i = 0; i < 16; i++) {
      await tester.tap(zoomOut);
    }
    await tester.pump();
    expect(_scale(tester), closeTo(0.1, 0.001));

    await tester.tap(find.byKey(const Key('roadmap-zoom-fit')));
    await tester.pump();
    final view = _view(tester);
    final first = stepCard(tester, 'S0');
    final last = stepCard(tester, 'S5');
    expect(first.left, greaterThanOrEqualTo(view.left));
    expect(last.right, lessThanOrEqualTo(view.right));
    expect(_scale(tester), lessThan(1.0));
  });

  testWidgets('the zoom block speaks its buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpCanvas(tester, canvasChain(2));
    expect(find.bySemanticsLabel('Zoom in'), findsOneWidget);
    expect(find.bySemanticsLabel('Zoom out'), findsOneWidget);
    expect(find.bySemanticsLabel('Fit the whole flow'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a tap opens a branch step as its own tree, on Progress; a '
      'drag on it pans instead', (tester) async {
    final router = await pumpTreeRouter(tester, treeSession(TreeApi()));
    router.go('/projects/p1/roadmap?view=canvas');
    await tester.pumpAndSettle();
    expect(find.byType(RoadmapCanvas), findsOneWidget, reason: 'top route');
    expect(stepBox('a'), findsOneWidget);
    expect(stepBox('r'), findsNothing);

    final before = _shift(tester);
    await tester.drag(find.text('Payments'), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      isNot(contains('/roadmap/a')),
    );
    expect((_shift(tester) - before).dx, greaterThan(60));

    // Single tap opens a floating window immediately; explicit chevron drills.
    await tapNode(tester, find.text('Payments'));
    expect(find.byKey(const Key('roadmap-window-a')), findsOneWidget);
    await tester.tap(find.byKey(const Key('roadmap-window-close-a')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open section').first);
    await tester.pumpAndSettle();
    final uri = router.routerDelegate.currentConfiguration.uri;
    expect(uri.path, '/projects/p1/roadmap/a');
    expect(uri.queryParameters['view'], isNull);
    expect(find.byType(RoadmapCanvas), findsNothing);
    await tester.tap(find.text('Canvas'));
    await tester.pumpAndSettle();
    expect(stepBox('a1'), findsOneWidget);
    expect(stepBox('a'), findsNothing);
  });

  testWidgets('a leaf step opens its window', (tester) async {
    final router = await pumpTreeRouter(tester, treeSession(TreeApi()));
    router.go('/projects/p1/roadmap?view=canvas');
    await tester.pumpAndSettle();
    await tapNode(tester, find.text('Search'));
    expect(find.byKey(const Key('roadmap-window-b')), findsOneWidget);
    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/projects/p1/roadmap',
    );
    // The leaf's own roadmap, in the window, named by its title bar.
    expect(
      tester.widget<Text>(find.byKey(const Key('roadmap-window-title-b'))).data,
      'Search',
    );
  });

  testWidgets('many steps without links run in rows that Fit shows whole', (
    tester,
  ) async {
    await pumpCanvas(tester, [
      canvasNode('R', null),
      canvasNode('A', 'R', position: 0),
      canvasNode('B', 'R', position: 1, dependsOn: ['A']),
      for (var i = 0; i < 87; i++) canvasNode('S$i', 'R', position: i + 2),
    ], size: const Size(1440, 800));
    expect(stepCard(tester, 'S1').top, stepCard(tester, 'S0').top);
    expect(stepCard(tester, 'S0').top, greaterThan(stepCard(tester, 'A').top));

    await tester.tap(find.byKey(const Key('roadmap-zoom-fit')));
    await tester.pump();
    final view = _view(tester);
    for (final id in ['A', 'S0', 'S10', 'S86']) {
      final card = stepCard(tester, id);
      expect(view.contains(card.topLeft), isTrue, reason: id);
      expect(view.contains(card.bottomRight), isTrue, reason: id);
    }
    expect(_scale(tester), greaterThan(0.35), reason: 'titles still read');
  });

  testWidgets('a full title line ends before the link handle', (tester) async {
    final box = await _titled(tester);
    expect(box.right - tester.getRect(find.text(_long)).right, greaterThan(12));
  });
}
