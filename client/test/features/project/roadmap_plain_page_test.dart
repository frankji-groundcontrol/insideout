import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/theme/block_menu_item.dart';
import 'package:insideout/chrome/product_dock.dart';
import 'package:insideout/features/prd/coach_bubble.dart';
import 'package:insideout/features/project/roadmap_band_scaffold.dart';
import 'package:insideout/features/project/roadmap_canvas_view.dart';

import '_roadmap_canvas_helpers.dart';
import '_roadmap_tree_helpers.dart';

void main() {
  testWidgets(
    'the page of a task without sub-tasks shows the task, with Edit',
    (tester) async {
      final router = await pumpTreeRouter(tester, treeSession(TreeApi()));
      router.go('/projects/p1/roadmap/a1?view=canvas');
      await tester.pumpAndSettle();

      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Add sub-task'), findsOneWidget);
      expect(find.text('Assignment history'), findsOneWidget);
      expect(find.text('Bands'), findsNothing);
    },
  );

  testWidgets('a roadmap the reader cannot open offers no coach and no views', (
    tester,
  ) async {
    final router = await pumpTreeRouter(tester, treeSession(TreeApi()));
    router.go('/projects/p1/roadmap');
    await tester.pumpAndSettle();
    expect(find.byType(CoachBubble), findsOneWidget);

    final gone = TreeApi();
    await gone.deleteRoadmapNode('a');
    final closed = await pumpTreeRouter(tester, treeSession(gone));
    closed.go('/projects/p1/roadmap/a');
    await tester.pumpAndSettle();
    expect(find.byType(CoachBubble), findsNothing);
    expect(find.text('Canvas'), findsNothing);
    expect(find.text('New item'), findsNothing);
  });

  for (final view in ['progress', 'bands', 'canvas', 'mine']) {
    testWidgets('at 1920 the title stands over the centred content: $view', (
      tester,
    ) async {
      final router = await pumpTreeRouter(tester, treeSession(TreeApi()));
      await tester.binding.setSurfaceSize(const Size(1920, 1000));
      router.go('/projects/p1/roadmap?view=$view');
      await tester.pumpAndSettle();
      final left = tester.getTopLeft(find.byKey(const Key('roadmap-title'))).dx;
      expect(left, (1920 - 1120) / 2);
      if (view == 'bands') {
        final slab = find.byKey(const Key('roadmap-band-slab')).first;
        expect(tester.getTopLeft(slab).dx, left);
        expect(find.byType(RoadmapBandScaffold), findsWidgets);
      }
    });
  }

  testWidgets('on a small phone the coach leaves the zoom block free', (
    tester,
  ) async {
    final router = await pumpTreeRouter(tester, treeSession(TreeApi()));
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(const Size(320, 568));
    router.go('/projects/p1/roadmap?view=canvas');
    await tester.pumpAndSettle();
    final zoom = tester.getRect(find.byType(RoadmapZoomControls));
    expect(zoom.overlaps(tester.getRect(find.byType(CoachBubble))), isFalse);
    expect(zoom.overlaps(tester.getRect(find.byType(ProductDock))), isFalse);
  });

  testWidgets('the zoom picked in Mine is not carried over to Canvas', (
    tester,
  ) async {
    final router = await pumpTreeRouter(
      tester,
      treeSession(TreeApi(), userId: 'u-dana'),
    );
    router.go('/projects/p1/roadmap?view=canvas');
    await tester.pumpAndSettle();
    final start = canvasMatrix(tester);
    await tester.tap(find.text('Mine'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('roadmap-zoom-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Canvas'));
    await tester.pumpAndSettle();
    expect(canvasMatrix(tester), start);
  });

  testWidgets('the task menu is in groups, Delete last and in red', (
    tester,
  ) async {
    final api = TreeApi();
    await pumpTreeCard(tester, treeSession(api), api.all[2]);
    await openNodeMenu(tester);
    expect(find.byType(PopupMenuDivider), findsNWidgets(5));
    final delete = tester.widget<Text>(find.text('Delete'));
    expect(delete.style?.color, isNotNull);
    final bottoms = [
      for (final e in find.byType(BlockMenuItem<String>).evaluate())
        tester.getRect(find.byWidget(e.widget)).bottom,
    ];
    expect(
      tester.getRect(find.text('Delete')).bottom,
      greaterThan((bottoms..sort())[bottoms.length - 2]),
    );
  });
}
