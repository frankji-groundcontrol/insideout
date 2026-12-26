import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/theme/block_button.dart';

import '../project/_roadmap_tree_helpers.dart';

// The deadlines page (2026-12-26): everything the reader manages by date,
// person or project, with what waits for their answer on top.
class _Api extends TreeApi {
  final answers = <(String, String, String, String)>[];
  final edits = <(String?, String?)>[];
  Map<String, dynamic>? agreement;

  @override
  Future<List<DeadlineItem>> listDeadlines() async => [
    for (final j in _items) DeadlineItem.fromJson(j),
  ];

  @override
  Future<RoadmapNode> answerDeadline(
    String nodeId,
    String action,
    String date, [
    String note = '',
  ]) async {
    answers.add((nodeId, action, date, note));
    return RoadmapNode.fromJson(_node(null));
  }

  @override
  Future<RoadmapNodeRead> readRoadmapNode(String nodeId) async =>
      RoadmapNodeRead(
        node: RoadmapNode.fromJson(_node(agreement)),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Loop project',
      );

  @override
  Future<RoadmapNode> updateRoadmapNode(
    String nodeId, {
    String? title,
    String? description,
    String? status,
    String? deadline,
    String? deadlineReason,
    String? acceptance,
    String? ownerId,
    String? completionReason,
    Map<String, String>? base,
  }) async {
    edits.add((deadline, deadlineReason));
    return RoadmapNode.fromJson(_node(agreement));
  }
}

Map<String, dynamic> _node(Map<String, dynamic>? agreement) => {
  'id': 'a',
  'projectId': 'p1',
  'title': 'Payments',
  'description': '',
  'status': 'pending',
  'position': 0,
  'deadline': '2026-12-30T12:00:00Z',
  'daysLeft': 4,
  'canWrite': true,
  'agreement': ?agreement,
};

Map<String, dynamic> _item(
  String title,
  String who,
  String project,
  int? days, [
  Map<String, dynamic>? agreement,
]) => {
  'id': title,
  'title': title,
  'status': 'pending',
  'projectId': project,
  'projectName': project,
  'workspaceId': 'w1',
  'path': [
    {'id': 'r', 'title': 'Ship'},
  ],
  'inChargeId': who,
  'inCharge': who,
  if (days != null) ...{'deadline': '2026-12-30', 'daysLeft': days},
  'agreement': ?agreement,
};

final _items = [
  _item('Refunds', 'dana', 'Shop', -2),
  _item('Search', 'leo', 'Shop', 0, {
    'agreed': true,
    'maySet': true,
    'by': 'ana',
    'suggested': '2027-01-08',
    'suggestedById': 'leo',
    'suggestedBy': 'leo',
    'note': 'The API is late',
    'answer': 'decide',
  }),
  _item('Launch', 'leo', 'Site', 20),
  _item('Someday', 'dana', 'Site', null),
];

Future<(GoRouter, _Api)> _open(
  WidgetTester tester, {
  String at = '/deadlines',
  Size size = const Size(1400, 1400),
  Map<String, dynamic>? agreement,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _Api()..agreement = agreement;
  final router = await pumpTreeRouter(tester, treeSession(api, userId: 'ana'));
  await tester.binding.setSurfaceSize(size);
  router.go(at);
  await tester.pumpAndSettle();
  return (router, api);
}

Finder _button(String label) => find.widgetWithText(BlockButton, label);

void main() {
  testWidgets('by date, filtered to what is late, then by person', (
    tester,
  ) async {
    final (router, _) = await _open(tester);
    expect(find.text('2 days late'), findsOneWidget);
    expect(find.text('Due today'), findsOneWidget, reason: 'asked, on top');
    expect(find.text('dana · Shop › Ship'), findsOneWidget);

    await tester.tap(find.text('Late · 1').first);
    await tester.pumpAndSettle();
    expect(find.text('Refunds'), findsOneWidget);
    expect(find.text('Launch'), findsNothing);

    await tester.tap(find.text('By person'));
    await tester.pumpAndSettle();
    expect(find.text('dana · 1 · 1 late'), findsOneWidget);
    await tester.tap(find.text('Late · 1').first);
    await tester.pumpAndSettle();
    expect(find.text('leo · 2'), findsOneWidget, reason: 'asked ones too');
    await tester.tap(find.text('Late · 1').first);
    await tester.pumpAndSettle();
    final query = router.routeInformationProvider.value.uri.queryParameters;
    expect(query, {'by': 'person', 'due': 'late'});
  });

  testWidgets('a suggested date is accepted or the old one kept', (
    tester,
  ) async {
    final (_, api) = await _open(tester);
    expect(find.text('Waiting for your answer · 1'), findsOneWidget);
    expect(find.text('leo suggests 2027-01-08'), findsOneWidget);
    expect(find.text('Reason: The API is late'), findsOneWidget);
    await tester.tap(_button('Accept 2027-01-08'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Keep 2026-12-30'));
    await tester.pumpAndSettle();
    expect(api.answers, [
      ('Search', 'accept', '2027-01-08', ''),
      ('Search', 'decline', '2027-01-08', ''),
    ]);
  });

  testWidgets('a task opens its details; its date is agreed or answered', (
    tester,
  ) async {
    final (router, api) = await _open(
      tester,
      agreement: {
        'by': 'leo',
        'waits': true,
        'maySet': false,
        'answer': 'agree',
      },
    );
    await tester.tap(find.text('Refunds'));
    await tester.pumpAndSettle();
    expect(find.text('Set by leo, not agreed yet'), findsOneWidget);

    await tester.tap(_button('Suggest another date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Send'));
    await tester.pumpAndSettle();
    expect(api.answers, isEmpty, reason: 'a suggestion says why');
    await tester.enterText(find.byType(EditableText).last, ' Away ');
    await tester.tap(_button('Send'));
    await tester.pumpAndSettle();
    final (id, action, _, note) = api.answers.single;
    expect((id, action, note), ('a', 'suggest', 'Away'));
    expect(find.textContaining('Waiting for leo.'), findsOneWidget);

    await tester.tap(_button('Open in roadmap'));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.toString(),
      // The project the task was read from (the fixture's node is in p1).
      '/projects/p1/roadmap/Refunds?view=canvas',
    );
  });

  testWidgets('the details say how close the date is, and offer Edit', (
    tester,
  ) async {
    final (_, api) = await _open(tester);
    await tester.tap(find.text('Refunds'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Due 2026-12-30'),
      ),
      findsOneWidget,
    );

    await tester.tap(_button('Edit'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Clear deadline'));
    await tester.tap(find.byTooltip('Clear deadline'));
    await tester.tap(_button('Save'));
    await tester.pumpAndSettle();
    expect(api.edits, [('', null)]);
  });

  testWidgets('it fits a phone', (tester) async {
    await _open(tester, size: const Size(360, 740));
    expect(tester.takeException(), isNull);
    expect(find.text('Deadlines'), findsOneWidget);
  });

  Future<_Api> edit(WidgetTester tester, Map<String, dynamic> agreement) async {
    final api = _Api();
    await pumpTreeCard(
      tester,
      treeSession(api),
      RoadmapNode.fromJson(_node(agreement)),
    );
    await openNodeMenu(tester);
    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('moving an agreed date asks for a reason', (tester) async {
    final api = await edit(tester, {
      'by': 'ana',
      'agreed': true,
      'maySet': true,
    });
    expect(find.byKey(const Key('deadline-why')), findsNothing);
    await tester.ensureVisible(find.byTooltip('Clear deadline'));
    await tester.tap(find.byTooltip('Clear deadline'));
    await tester.pumpAndSettle();
    await tester.tap(_button('Save'));
    await tester.pumpAndSettle();
    expect(api.edits, isEmpty);
    expect(
      find.text('Say why, so the other side can agree again.'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('deadline-why')), 'Dropped');
    await tester.tap(_button('Save'));
    await tester.pumpAndSettle();
    expect(api.edits, [('', 'Dropped')]);
  });

  testWidgets('a date given to the reader is not theirs to move', (
    tester,
  ) async {
    await edit(tester, {'by': 'leo', 'agreed': true, 'maySet': false});
    expect(find.byTooltip('Clear deadline'), findsNothing);
    expect(
      find.textContaining('This date is agreed with someone else'),
      findsOneWidget,
    );
  });
}
