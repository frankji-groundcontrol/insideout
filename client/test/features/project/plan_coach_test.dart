import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/plan_change_row.dart';
import 'package:insideout/features/project/plan_coach.dart';
import 'package:insideout/features/project/roadmap_controller.dart';
import 'package:insideout/features/project/roadmap_window_layer.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:provider/provider.dart';

import '../prd/coach_agent_harness.dart';
import '_project_model_helpers.dart';

const _said = {'kind': 'said', 'quote': 'we need refunds', 'checked': true};

/// Three changes: a task, one below it, and a new date.
final _list = ChangeList.fromJson({
  'id': 'l1',
  'state': 'open',
  'summary': 'Add refunds',
  'changes': [
    {
      'action': 'add',
      'ref': 'pay',
      'title': 'Refunds',
      'reason': 'Asked for',
      'source': _said,
    },
    {
      'action': 'add',
      'parentId': 'pay',
      'title': 'Refund by mail',
      'reason': 'A step of it',
      'source': {..._said, 'checked': false},
    },
    {
      'action': 'edit',
      'taskId': 't1',
      'deadline': '2027-01-15',
      'reason': 'It takes longer',
      'source': {'kind': 'task', 'taskId': 't1'},
    },
  ],
  'titles': {'t1': 'Receipts'},
});

class _PlanApi extends FakeApi {
  List<ChangeList> lists = [_list];
  List<PlanFinding> attention = const [];
  List<int>? accepted;
  ApiException? refused;
  int undone = 0;
  int chats = 0;

  Conversation _chat(String id) =>
      Conversation(id: id, projectId: 'p1', stage: 'clarify', status: 'active');

  @override
  Future<ProjectDetail> getProject(String id) async =>
      projectDetail({'id': id});

  @override
  Future<List<RoadmapNode>> listRoadmap(String projectId) async => [
    RoadmapNode(
      id: 't1',
      projectId: 'p1',
      title: 'Receipts',
      description: '',
      status: 'pending',
      position: 0,
      deadline: '2027-01-02',
    ),
  ];

  @override
  Future<RoadmapProgress> roadmapProgress(String projectId) async =>
      RoadmapProgress(
        now: const [],
        needsDeadline: const [],
        next: const [],
        doneCount: 0,
      );

  @override
  Future<List<ChangeList>> changeLists(String projectId) async => lists;

  @override
  Future<List<PlanFinding>> planCheck(String projectId) async => attention;

  @override
  Future<ChangeList> decideChanges(String listId, List<int> accept) async {
    if (refused case final no?) throw no;
    accepted = accept;
    final decided = ChangeList(
      id: listId,
      state: accept.isEmpty ? 'rejected' : 'accepted',
      decidedAt: DateTime.now(),
      changes: [
        for (final i in accept)
          PlanChange(
            action: _list.changes[i].action,
            reason: '',
            accepted: true,
          ),
      ],
    );
    lists = [
      for (final l in lists) l.id == listId ? decided : l,
    ];
    return decided;
  }

  @override
  Future<ChangeList> undoChanges(String listId) async {
    undone++;
    lists = const [];
    return ChangeList(id: listId, state: 'undone', changes: const []);
  }

  @override
  Future<List<Conversation>> listProjectConversations(
    String projectId, {
    String search = '',
  }) async => chats == 0 ? const [] : [_chat('c$chats')];

  @override
  Future<Conversation> newProjectConversation(
    String projectId,
    String locale,
  ) async => _chat('c${++chats}');

  @override
  Future<List<ChatMessage>> listMessages(String conversationId) async =>
      const [];

  @override
  Future<Conversation> getConversation(String id) async => _chat(id);
}

class _Page {
  final api = _PlanApi();
  final workers = <FakeWorker>[];
  final opened = <String>[];
  late final controller = RoadmapController(api, projectId: 'p1', live: false);

  Future<void> pump(
    WidgetTester tester, {
    String? ask,
    bool agent = true,
  }) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(controller.dispose);
    final session = Session()..api = api;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider(create: (_) => Appearance()..locale = 'en-US'),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: RoadmapWindowScope(
              tap: opened.add,
              open: opened.add,
              drill: opened.add,
              changes: controller.changes,
              child: PlanCoach(
                controller: controller,
                ask: ask,
                openWorker: !agent
                    ? null
                    : ({required onMessage, required onBroken}) {
                        final w = FakeWorker()
                          ..say = onMessage
                          ..breakDown = onBroken;
                        workers.add(w);
                        return w;
                      },
              ),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester, String tooltip) async {
    await tester.tap(find.byTooltip(tooltip));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await settle(tester);
  }
}

const _waiting = 'Open the coach: something waits for you';

BlockButton _accept(WidgetTester tester) => tester
    .widgetList<BlockButton>(find.byType(BlockButton))
    .firstWhere((b) => b.label.startsWith('Accept'));

void main() {
  test('an added task and what hangs from it are ticked together', () {
    expect(_list.tick({0, 1, 2}, 0, false), {2});
    expect(_list.tick({2}, 1, true), {0, 1, 2});
    expect(_list.tick({0, 1, 2}, 1, false), {0, 2});
  });

  testWidgets('a waiting list marks the bubble and is decided per change', (
    tester,
  ) async {
    final page = _Page();
    await page.pump(tester);
    await page.open(tester, _waiting);
    // The chat is made at the first opening, about the project.
    expect(page.workers.single.sent.first['projectId'], 'p1');

    await page.tap(tester, 'Review');
    expect(find.text('Due: 2027-01-15'), findsOneWidget);
    expect(find.text('Now: 2027-01-02'), findsOneWidget);
    expect(find.text('You said: “we need refunds”'), findsOneWidget);
    expect(
      find.text('Your agent quotes you: “we need refunds”'),
      findsOneWidget,
    );

    await page.tap(tester, 'Add “Refunds” at the top');
    expect(_accept(tester).label, 'Accept 1');
    // Ticked again, it brings back what went with it.
    await page.tap(tester, 'Add “Refunds” at the top');
    expect(_accept(tester).label, 'Accept 3');
    await page.tap(tester, 'Add “Refunds” at the top');
    await page.tap(tester, 'Accept 1');
    expect(page.api.accepted, [2]);
    expect(find.byType(PlanChangeRow), findsNothing);

    await page.tap(tester, 'Undo');
    expect(page.api.undone, 1);
    expect(find.text('Undo'), findsNothing);
  });

  test('only what was decided last, and lately, is offered for undo', () {
    final now = DateTime(2027, 1, 20);
    ChangeList list(String id, String state, int? daysAgo) => ChangeList(
      id: id,
      state: state,
      changes: const [],
      decidedAt: daysAgo == null ? null : now.subtract(Duration(days: daysAgo)),
    );
    String? of(List<ChangeList> lists) => ChangeList.undoable(lists, now)?.id;
    final open = list('open', 'open', null);
    expect(of([open]), isNull);
    expect(
      of([open, list('a', 'accepted', 3), list('b', 'accepted', 1)]),
      'b',
      reason: 'an older list can be decided later',
    );
    expect(of([list('a', 'undone', 1), list('b', 'accepted', 2)]), isNull);
    expect(of([list('a', 'accepted', 8)]), isNull);
  });

  testWidgets('several waiting lists show, each to be reviewed', (
    tester,
  ) async {
    final page = _Page();
    page.api.lists = [
      for (var i = 0; i < 5; i++)
        ChangeList(id: '$i', state: 'open', changes: const [], summary: 'S$i'),
    ];
    await page.pump(tester, agent: false);
    await page.open(tester, _waiting);
    expect(find.text('Review'), findsNWidgets(3));
    expect(find.text('Older suggestions after these: 2'), findsOneWidget);
  });

  testWidgets('a refused list stays open and marks the change', (tester) async {
    final page = _Page();
    page.api.refused = ApiException(
      'no',
      status: 409,
      code: 'changes_refused',
      problems: {2: 'change_stale'},
    );
    await page.pump(tester);
    await page.open(tester, _waiting);
    await page.tap(tester, 'Review');
    await page.tap(tester, 'Accept 3');
    expect(
      find.text('The task has changed since this was suggested.'),
      findsOneWidget,
    );
    expect(_accept(tester).onPressed, isNotNull);
  });

  testWidgets('what the page asks is sent once, in a new chat', (tester) async {
    final page = _Page();
    page.api.lists = const [];
    page.api.chats = 1; // an earlier chat stays as it is
    await page.pump(tester, ask: 'What now?');
    final first = page.workers.single;
    expect(first.sent.first['conversationId'], 'c2');
    first.say({'type': 'ready'});
    await page.settle(tester);
    expect(first.prompts, ['What now?']);
    first.say({'type': 'done'});
    await page.settle(tester);
    first.say({'type': 'ready'});
    await page.settle(tester);
    expect(first.prompts, hasLength(1));
  });

  testWidgets('without an agent the check still shows and opens its task', (
    tester,
  ) async {
    final page = _Page();
    page.api
      ..lists = const []
      ..attention = const [
        PlanFinding(kind: 'late', id: 't1', title: 'Receipts', daysLeft: -3),
        PlanFinding(kind: 'undated', id: 't2', title: 'Later'),
      ];
    await page.pump(tester, agent: false);
    await page.open(tester, 'Open the coach');
    await page.tap(tester, 'Show');
    expect(find.text('3 days late'), findsOneWidget);
    expect(
      find.text('Without a date: 1. With nobody in charge: 0.'),
      findsOneWidget,
    );
    await page.tap(tester, 'Receipts');
    expect(page.opened, ['t1']);
  });
}
