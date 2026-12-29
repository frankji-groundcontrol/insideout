import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';

import 'package:insideout/features/project/roadmap_page.dart';

import '_roadmap_canvas_helpers.dart';
import '_roadmap_tree_helpers.dart';

// The view a person picks stays: in the address for a reload, and on the way
// back from a task opened from it.

class _RefusingApi extends TreeApi {
  bool refuse = true;
  String? made;

  @override
  Future<RoadmapNode> createRoadmapNode(
    String projectId,
    String title, {
    String? parentId,
  }) async {
    if (refuse) throw ApiException('no', status: 503);
    made = title;
    return node('new', title, parentId);
  }
}

void main() {
  testWidgets('a picked view is kept in the address and on the way back', (
    tester,
  ) async {
    final api = TreeApi();
    final router = await pumpTreeRouter(tester, treeSession(api));
    String at() => router.routeInformationProvider.value.uri.toString();
    router.go('/projects/p1/roadmap');
    await tester.pumpAndSettle();
    final page = tester.state(find.byType(RoadmapPage));

    await tester.tap(find.text('Canvas'));
    await tester.pumpAndSettle();
    expect(at(), '/projects/p1/roadmap?view=canvas');
    expect(tester.state(find.byType(RoadmapPage)), same(page));
    expect(stepBox('a'), findsOneWidget);

    // Explicit chevron button on branch step drills into its subtree.
    await tester.tap(find.byTooltip('Open section').first);
    await tester.pumpAndSettle();
    expect(at(), '/projects/p1/roadmap/a');
    // The app's Back leads to the plain address of the roadmap.
    router.go('/projects/p1/roadmap');
    await tester.pumpAndSettle();
    expect(stepBox('a'), findsOneWidget);
    expect(at(), '/projects/p1/roadmap?view=canvas');

    // Another address under the same page changes the view.
    router.go('/projects/p1/roadmap?view=bands');
    await tester.pumpAndSettle();
    expect(find.text('LATER'), findsOneWidget);
  });

  testWidgets('a refused new item keeps the form and its text', (tester) async {
    final api = _RefusingApi();
    final router = await pumpTreeRouter(tester, treeSession(api));
    router.go('/projects/p1/roadmap');
    await tester.pumpAndSettle();
    await tester.tap(find.text('New item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Refund rules');
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    expect(find.text('Refund rules'), findsOneWidget);

    api.refuse = false;
    await tester.tap(find.text('Add').last);
    await tester.pumpAndSettle();
    expect(api.made, 'Refund rules');
    expect(find.byType(Dialog), findsNothing);
  });
}
