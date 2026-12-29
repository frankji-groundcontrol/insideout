import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/models.dart';

import '../project/_roadmap_tree_helpers.dart';

// My Work (2026-12-26): the caller's tasks across projects as one tree. The
// scripted tree is Ship > {Payments (dana) > Refunds, Search}; dana holds
// Payments.
class _Api extends TreeApi {
  bool empty = false;

  /// A second project the caller has work in.
  bool second = false;
  final checked = <String>[];

  static const _hiring = {
    'id': 'z',
    'projectId': 'p2',
    'title': 'Hiring',
    'status': 'pending',
  };

  @override
  Future<List<RoadmapNode>> listRoadmap(String projectId) async =>
      projectId == 'p2'
      ? [RoadmapNode.fromJson(_hiring)]
      : await super.listRoadmap(projectId);

  @override
  Future<List<ChangeList>> changeLists(String projectId) async => const [];

  @override
  Future<List<PlanFinding>> planCheck(String projectId) async {
    checked.add(projectId);
    return const [
      PlanFinding(kind: 'late', id: 'a1', title: 'Refunds!', daysLeft: -3),
    ];
  }

  @override
  Future<List<MyRoadmapRoot>> listMyRoadmap() async => [
    if (!empty) MyRoadmapRoot(read: await readRoadmapNode('a')),
    if (second)
      MyRoadmapRoot(
        read: RoadmapNodeRead.fromJson({
          'node': _hiring,
          'projectId': 'p2',
          'projectName': 'People project',
        }),
      ),
  ];
}

Future<(GoRouter, _Api)> _open(
  WidgetTester tester, {
  String at = '/my-work',
  bool empty = false,
  Size size = const Size(1400, 900),
  bool second = false,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _Api()
    ..empty = empty
    ..second = second;
  final router = await pumpTreeRouter(
    tester,
    treeSession(api, userId: 'u-dana'),
  );
  // The helper sizes the surface for a desk.
  await tester.binding.setSurfaceSize(size);
  router.go(at);
  await tester.pumpAndSettle();
  return (router, api);
}

Uri _uri(GoRouter r) => r.routeInformationProvider.value.uri;

void main() {
  testWidgets('the arrow folds and unfolds in place', (tester) async {
    final (router, _) = await _open(tester);
    expect(find.text('Payments'), findsOneWidget);
    expect(find.text('To do · Loop project › Ship'), findsOneWidget);
    expect(find.text('Refunds'), findsOneWidget, reason: 'a single tree');
    expect(find.text('Search'), findsNothing, reason: 'not dana’s');

    await tester.tap(find.byTooltip('Hide sub-tasks of Payments'));
    await tester.pumpAndSettle();
    expect(find.text('Refunds'), findsNothing);
    expect(_uri(router).queryParameters['task'], isNull);
  });

  testWidgets(
    'a title opens details beside the tree; its button the full tree',
    (tester) async {
      final (router, _) = await _open(tester);
      await tester.tap(find.text('Refunds'));
      await tester.pumpAndSettle();
      expect(_uri(router).queryParameters['task'], 'a1');
      expect(find.text('Loop project › Ship › Payments'), findsOneWidget);
      expect(find.text('dana (from Payments)'), findsOneWidget);
      expect(find.text('retry the charge once'), findsOneWidget);
      expect(find.text('Payments'), findsOneWidget, reason: 'the tree stays');

      await tester.tap(find.text('Open in roadmap'));
      await tester.pumpAndSettle();
      expect(_uri(router).toString(), '/projects/p1/roadmap/a1?view=canvas');
    },
  );

  testWidgets('deleting the open task from its menu says it is gone', (
    tester,
  ) async {
    final (_, api) = await _open(tester, at: '/my-work?task=a1');
    await openNodeMenu(tester);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(GestureDetector, 'Delete').last);
    await tester.pumpAndSettle();
    expect(api.deletes.single.nodeId, 'a1');
    expect(find.text('Not in your work'), findsOneWidget);
  });

  testWidgets('a phone shows the details alone, and closing returns', (
    tester,
  ) async {
    final (router, _) = await _open(tester, size: const Size(360, 740));
    await tester.tap(find.text('Refunds'));
    await tester.pumpAndSettle();
    expect(find.text('By date'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('By date'), findsOneWidget);
    expect(_uri(router).queryParameters['task'], isNull);
  });

  testWidgets('the other angles group by date and name who is waited on', (
    tester,
  ) async {
    await _open(tester);
    await tester.tap(find.text('By date'));
    await tester.pumpAndSettle();
    expect(find.text('No date · 1'), findsOneWidget);
    expect(find.text('Refunds'), findsOneWidget);

    await tester.tap(find.text('Waiting on others'));
    await tester.pumpAndSettle();
    expect(find.text('Not waiting on anyone'), findsOneWidget);
  });

  testWidgets('the coach is about the project; a late task opens here', (
    tester,
  ) async {
    final (router, api) = await _open(tester);
    expect(api.checked, ['p1']);
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    expect(find.text('Another project'), findsNothing);
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Refunds!'));
    await tester.pumpAndSettle();
    expect(_uri(router).toString(), '/my-work?view=tree&task=a1');
  });

  testWidgets('with several projects the person picks, and can switch', (
    tester,
  ) async {
    final (_, api) = await _open(tester, second: true);
    expect(api.checked, isEmpty);
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Loop project').last);
    await tester.pumpAndSettle();
    expect(api.checked, ['p1']);
    expect(find.text('About Loop project'), findsOneWidget);
    await tester.tap(find.text('Another project'));
    await tester.pumpAndSettle();
    expect(find.text('Which project is it about?'), findsOneWidget);
  });

  testWidgets('nobody’s work yet reads as empty', (tester) async {
    await _open(tester, empty: true);
    expect(find.text('No tasks yet'), findsOneWidget);
  });
}
