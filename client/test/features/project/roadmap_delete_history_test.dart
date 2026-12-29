import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/project/roadmap_node_card.dart';
import 'package:insideout/features/project/roadmap_step_box.dart';

import '_roadmap_tree_helpers.dart';

// rv5-TREEB-10 on the web: a subtree with history deletes only after the
// person has read what goes with it, and then with force. rv5-TREEX-02:
// deleting the opened root leaves for the parent's tree, not a dead route.

/// Picks Delete in [title]'s menu in [view]: the Canvas shows steps, so an
/// opened root is deleted from its Bands card.
Future<void> _askInMenu(
  WidgetTester tester,
  String title, {
  String view = 'Canvas',
}) async {
  await tester.tap(find.text(view));
  await tester.pumpAndSettle();
  final card = find
      .ancestor(
        of: find.text(title),
        matching: find.byWidgetPredicate(
          (w) => w is RoadmapNodeCard || w is RoadmapStepBox,
        ),
      )
      .first;
  await tester.tap(
    find.descendant(of: card, matching: find.byType(PopupMenuButton<String>)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Delete').last);
  await tester.pumpAndSettle();
}

/// The same, and says yes to the question.
Future<void> _deleteFromMenu(
  WidgetTester tester,
  String title, {
  String view = 'Canvas',
}) async {
  await _askInMenu(tester, title, view: view);
  await tester.tap(find.text('Delete').last);
  await tester.pumpAndSettle();
}

const _question =
    'Delete “Payments” and its sub-task? That includes 1 finished task and '
    '1 evidence record. You cannot undo this.';

void main() {
  testWidgets('one question names a branch\'s history, then force is sent', (
    tester,
  ) async {
    final api = TreeApi()..history = true;
    final router = await pumpTreeRouter(tester, treeSession(api));
    router.go('/projects/p1/roadmap');
    await tester.pumpAndSettle();
    await _askInMenu(tester, 'Payments');

    expect(find.text(_question), findsOneWidget);
    expect(api.deletes, isEmpty);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(api.deletes, [(nodeId: 'a', force: true)]);
    expect(find.text('Payments'), findsNothing);
  });

  testWidgets('declining the question deletes nothing', (tester) async {
    final api = TreeApi()..history = true;
    final router = await pumpTreeRouter(tester, treeSession(api));
    router.go('/projects/p1/roadmap');
    await tester.pumpAndSettle();
    await _askInMenu(tester, 'Payments');

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.deletes, isEmpty);
    expect(find.text('Payments'), findsWidgets);
  });

  testWidgets('history recorded after the question is asked about', (
    tester,
  ) async {
    final api = TreeApi()
      ..history = true
      ..late = true;
    final router = await pumpTreeRouter(tester, treeSession(api));
    router.go('/projects/p1/roadmap');
    await tester.pumpAndSettle();
    await _deleteFromMenu(tester, 'Payments');
    expect(api.deletes, [(nodeId: 'a', force: false)]);
    expect(find.text(_question), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(api.deletes.last, (nodeId: 'a', force: true));
  });

  testWidgets('deleting the opened root opens the parent\'s tree', (
    tester,
  ) async {
    final api = TreeApi();
    final router = await pumpTreeRouter(tester, treeSession(api));
    router.go('/projects/p1/roadmap/a');
    await tester.pumpAndSettle();
    await _deleteFromMenu(tester, 'Payments', view: 'Groups');

    expect(
      router.routeInformationProvider.value.uri.path,
      '/projects/p1/roadmap/r',
    );
    await tester.tap(find.text('Canvas'));
    await tester.pumpAndSettle();
    expect(find.text('Search'), findsWidgets);
  });

  testWidgets('deleting an opened top-level root opens the whole tree', (
    tester,
  ) async {
    final api = TreeApi();
    final router = await pumpTreeRouter(tester, treeSession(api));
    router.go('/projects/p1/roadmap/r');
    await tester.pumpAndSettle();
    await _deleteFromMenu(tester, 'Ship', view: 'Groups');

    expect(
      router.routeInformationProvider.value.uri.path,
      '/projects/p1/roadmap',
    );
  });

  testWidgets('a task without sub-tasks asks once, naming its evidence', (
    tester,
  ) async {
    final api = TreeApi()..history = true;
    await pumpTreeCard(tester, treeSession(api), api.all[2]);
    await openNodeMenu(tester);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Delete “Refunds” and its 1 evidence record? You cannot undo this.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(api.deletes, [(nodeId: 'a1', force: true)]);
  });
}
