import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/access/ask_access.dart';
import 'package:insideout/features/alerts/urgent_ask.dart';
import 'package:insideout/features/deadlines/deadlines_page.dart';
import 'package:insideout/features/my_work/my_work_page.dart';
import 'package:insideout/features/project/project_page.dart';
import 'package:insideout/session/alerts.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:provider/provider.dart';

import '../project/_roadmap_tree_helpers.dart';

// The pages beside the bell: they show what the bell counts, and what a person
// sends stays in the dialog until it is saved.
class _Api extends TreeApi {
  Map<String, dynamic> body = {};
  List<Map<String, dynamic>> dates = [];
  final calls = <String>[];
  Completer<void>? hold;
  Object? fails;
  var gone = false;

  @override
  Future<ProjectDetail> getProject(String id) async => gone
      ? throw ApiException('gone', status: 404, code: 'not_found')
      : super.getProject(id);

  @override
  Future<Alerts> alerts() async => Alerts.fromJson(body);

  @override
  Future<List<DeadlineItem>> listDeadlines() async => [
    for (final j in dates) DeadlineItem.fromJson(j),
  ];

  @override
  Future<RoadmapNode> answerDeadline(
    String nodeId,
    String action,
    String date, [
    String note = '',
  ]) async {
    calls.add('$action $nodeId $date');
    await hold?.future;
    return (await readRoadmapNode('a')).node;
  }

  @override
  Future<void> askAccess(PageKind kind, String id, String note) async {
    if (fails case final e?) throw e;
    calls.add('access $id $note');
  }

  @override
  Future<void> askUrgently(String nodeId, String reason) async {
    if (fails case final e?) throw e;
    calls.add('urgent $nodeId $reason');
  }

  /// Ana's Payments waits on Search, which has another owner.
  static final _mine = RoadmapNode.fromJson({
    'id': 'a',
    'projectId': 'p1',
    'title': 'Payments',
    'status': 'pending',
    'ownerId': 'ana',
    'dependsOn': ['b'],
  });

  @override
  Future<List<RoadmapNode>> listRoadmap(String projectId) async => [
    _mine,
    ...all.where((n) => n.id == 'b'),
  ];

  @override
  Future<List<MyRoadmapRoot>> listMyRoadmap() async => [
    MyRoadmapRoot(
      read: RoadmapNodeRead(
        node: _mine,
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Loop project',
      ),
    ),
  ];
}

Map<String, dynamic> _date(String id) => {
  'id': id,
  'title': 'Task $id',
  'status': 'pending',
  'projectId': 'p1',
  'projectName': 'Shop',
  'workspaceId': 'w1',
  'inChargeId': 'ana',
  'inCharge': 'ana',
  'deadline': '2026-12-30',
  'daysLeft': 4,
  'agreement': {
    'by': 'Olive',
    'byId': 'olive',
    'waits': true,
    'answer': 'agree',
  },
};

Finder _button(String label) => find.widgetWithText(BlockButton, label);

Future<(_Api, AlertsController)> _pump(
  WidgetTester tester,
  Widget child, {
  void Function(_Api api)? setUp,
}) async {
  final api = _Api();
  setUp?.call(api);
  final session = treeSession(api, userId: 'ana');
  final alerts = AlertsController(session);
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => child)],
  );
  addTearDown(router.dispose);
  await tester.binding.setSurfaceSize(const Size(1400, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<Session>.value(value: session),
        ChangeNotifierProvider(create: (_) => alerts),
        ChangeNotifierProvider(create: (_) => LoopFocus()),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return (api, alerts);
}

void main() {
  testWidgets('Deadlines shows a new date once the bell counts it', (
    tester,
  ) async {
    final (api, alerts) = await _pump(tester, const DeadlinesPage());
    expect(find.text('Task n1'), findsNothing);
    api.dates = [_date('n1')];
    api.body = {
      'answers': [_date('n1')],
    };
    await alerts.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Task n1'), findsWidgets);
  });

  testWidgets('all the dates of one person are agreed with one button', (
    tester,
  ) async {
    final (api, _) = await _pump(
      tester,
      const DeadlinesPage(),
      setUp: (api) => api.dates = [for (var i = 0; i < 7; i++) _date('n$i')],
    );
    expect(_button('Agree to 2026-12-30'), findsNWidgets(2));
    expect(_button('Show all (7)'), findsOneWidget);
    await tester.tap(_button('Agree to all 7 dates from Olive'));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty, reason: 'it asks first');
    await tester.tap(_button('Agree to all'));
    await tester.pumpAndSettle();
    expect(api.calls, [for (var i = 0; i < 7; i++) 'agree n$i 2026-12-30']);
  });

  testWidgets('a double click answers once', (tester) async {
    final (api, _) = await _pump(
      tester,
      const DeadlinesPage(),
      setUp: (api) => api
        ..dates = [_date('n1')]
        ..hold = Completer(),
    );
    await tester.tap(_button('Agree to 2026-12-30'));
    await tester.tap(_button('Agree to 2026-12-30'));
    await tester.pump();
    await tester.tap(_button('Agree to 2026-12-30'));
    api.hold!.complete();
    await tester.pumpAndSettle();
    expect(api.calls, ['agree n1 2026-12-30']);
  });

  testWidgets('what a task waits on opens from Waiting on others', (
    tester,
  ) async {
    await _pump(tester, const MyWorkPage(view: 'waiting'));
    await tester.tap(_button('Open Search'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
  });

  testWidgets('a request that fails stays in the dialog', (tester) async {
    final (api, _) = await _pump(
      tester,
      const Scaffold(
        body: AskAccessButton(kind: PageKind.prd, id: 'x'),
      ),
      setUp: (api) => api.fails = ApiException('down', status: 500),
    );
    await tester.tap(_button('Ask for access'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'I test it');
    await tester.tap(_button('Send'));
    await tester.pumpAndSettle();
    expect(find.text('I test it'), findsOneWidget);
    expect(find.text('Server hiccup — try again'), findsOneWidget);

    // Sent, but the server does not say anyone got it: no promise is made.
    api.fails = null;
    await tester.tap(_button('Send'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(
      find.textContaining('Ask one of its managers for the workspace code'),
      findsOne,
    );
  });

  testWidgets('an open request is still asked after a reload', (tester) async {
    await _pump(
      tester,
      const Scaffold(
        body: AskAccessButton(kind: PageKind.prd, id: 'x'),
      ),
      setUp: (api) => api.body = {
        'asked': ['x'],
      },
    );
    expect(
      find.text('Asked. You will get a message with the answer.'),
      findsOneWidget,
    );
    expect(_button('Ask for access'), findsNothing);
  });

  testWidgets('the details of a task show who needs it urgently and why', (
    tester,
  ) async {
    final node = RoadmapNode.fromJson({
      'id': 'a',
      'projectId': 'p1',
      'title': 'Payments',
      'status': 'pending',
      'ownerId': 'ana',
    });
    await _pump(
      tester,
      Scaffold(body: UrgentAsk(node: node)),
      setUp: (api) => api.body = {
        'urgent': [
          {
            'id': 'u',
            'kind': 'urgent',
            'fromId': 'lee',
            'from': 'Lee',
            'to': 'Ana',
            'note': 'The launch waits',
            'page': {'kind': 'task', 'id': 'a', 'title': 'Payments'},
            'createdAt': '2026-12-26T00:00:00Z',
            'read': false,
          },
        ],
      },
    );
    expect(find.text('Lee: “The launch waits”'), findsOneWidget);
  });

  testWidgets('a project that was taken away says so once the bell changes', (
    tester,
  ) async {
    final (api, alerts) = await _pump(tester, const ProjectPage(id: 'p1'));
    expect(find.text('Post an update'), findsOneWidget);
    await alerts.refresh();
    api.gone = true;
    api.body = {
      'answers': [_date('n1')],
    };
    await alerts.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Post an update'), findsNothing);
    expect(find.text('You cannot open this page'), findsOneWidget);
  });
}
