import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/api/requests.dart';
import 'package:insideout/features/access/ask_access.dart';
import 'package:insideout/features/alerts/urgent_ask.dart';
import 'package:insideout/features/project/plan_card.dart';
import 'package:insideout/features/project/plan_coach.dart';
import 'package:insideout/features/project/project_leaf_evidence.dart';
import 'package:insideout/features/project/withheld_project.dart';
import 'package:insideout/features/project/roadmap_dependency_picker.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

RoadmapNode _node(String id, {String? owner, String status = 'pending'}) =>
    RoadmapNode(
      id: id,
      projectId: 'project',
      title: 'Item $id',
      description: '',
      status: status,
      position: 0,
      ownerId: owner,
    );

Future<void> _pumpPhone(WidgetTester tester, Widget content) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Appearance(store: MemorySettingsStore(), locale: 'en-US'),
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: content)),
      ),
    ),
  );
}

void main() {
  test('evidence counts leaves at any level, never the branch as well', () {
    final child = RoadmapNode.fromJson({
      'id': 'child',
      'title': 'First child',
      'projectId': 'project',
      'parentId': 'branch',
      'status': 'validated',
    });
    final rows = finishedLeaves([
      _node('branch', status: 'done'),
      child,
      _node('other', status: 'done'),
      _node('next'),
    ]);
    expect(rows.map((n) => n.id), ['child', 'other']);
  });

  test('a task shows the full change list only when it touches this tree', () {
    const mixed = ChangeList(
      id: 'list',
      state: 'open',
      changes: [
        PlanChange(action: 'edit', taskId: 'sibling', reason: 'One'),
        PlanChange(action: 'add', parentId: 'child', reason: 'Two'),
      ],
    );
    expect(touchesTree(mixed, {'child'}), isTrue);
    expect(touchesTree(mixed, {'other'}), isFalse);
    expect(touchesTree(mixed, null), isTrue);
  });

  testWidgets('a member can request the project or open shared tasks', (
    tester,
  ) async {
    await _pumpPhone(tester, const WithheldProject(projectId: 'project'));
    expect(find.text('Roadmap'), findsOneWidget);
    expect(find.text('Ask for access'), findsOneWidget);
    final request = tester.widget<AskAccessButton>(
      find.byType(AskAccessButton),
    );
    expect(request.id, 'project');
    expect(request.kind, PageKind.project);
    expect(tester.takeException(), isNull);
  });

  testWidgets('older suggestions can be reviewed without deciding newer ones', (
    tester,
  ) async {
    final reviewed = <String>[];
    await _pumpPhone(
      tester,
      PlanCard(
        open: [
          for (int i = 1; i <= 8; i++)
            ChangeList(
              id: '$i',
              summary: 'Plan $i',
              changes: const [],
              state: 'open',
            ),
        ],
        findings: const [],
        made: null,
        maxText: 140,
        onReview: (list) => reviewed.add(list.id),
        onUndo: (_) {},
      ),
    );
    expect(find.text('Review'), findsNWidgets(3));
    final show = find.text('Show');
    await tester.ensureVisible(show);
    await tester.tap(show);
    await tester.pumpAndSettle();
    expect(find.text('Review'), findsNWidgets(8));
    final last = find.text('Review').last;
    await tester.ensureVisible(last);
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(reviewed, ['8']);
    expect(tester.getSize(find.byType(PlanCard)).height, lessThan(220));
  });

  testWidgets('dependency search can reach later matches and resets paging', (
    tester,
  ) async {
    await _pumpPhone(
      tester,
      RoadmapDependencyPicker(
        node: _node('active'),
        all: [for (var i = 1; i <= 25; i++) _node('$i')],
      ),
    );
    expect(find.text('Item 13'), findsNothing);
    final more = find.text('Show more matches (13 left)');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Item 13'), findsOneWidget);
    expect(find.text('Item 25'), findsNothing);
    await tester.enterText(find.byType(TextField), 'item 25');
    await tester.pumpAndSettle();
    expect(find.text('Item 25'), findsOneWidget);
    expect(find.textContaining('Show more matches'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('Item 13'), findsNothing);
    expect(more, findsOneWidget);
  });

  test('the check follows the opened task and keeps the selected view', () {
    expect(getPlanCheck('p').path, '/projects/p/check');
    expect(getPlanCheck('p', rootId: 't').path, '/projects/p/check?root=t');
    final link = Uri.parse('/projects/p/roadmap/t?ask=commit&view=bands#x');
    expect(consumePlanAsk(link), '/projects/p/roadmap/t?view=bands#x');
    expect(consumePlanAsk(Uri.parse('/roadmap?ask=commit')), '/roadmap');
  });

  test('urgent requests follow the responsible person even when inherited', () {
    final node = _node('a');
    const mine = RoadmapInCharge(userId: 'me', name: 'Owner');
    const other = RoadmapInCharge(userId: 'them', name: 'Owner');
    expect(canAskUrgently(node, 'me', mine), isFalse);
    expect(canAskUrgently(node, 'me', null), isFalse);
    expect(canAskUrgently(node, 'me', other), isTrue);
    expect(canAskUrgently(_node('b', owner: 'me'), 'me', other), isFalse);
    expect(canAskUrgently(_node('c', owner: 'them'), 'me', null), isTrue);
    const unknown = RoadmapInCharge(userId: '', name: '');
    expect(canAskUrgently(node, 'me', unknown), isFalse);
    for (final status in ['done', 'validated']) {
      expect(canAskUrgently(_node('d', status: status), 'me', other), isFalse);
    }
  });
}
