import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/alerts/alerts_host.dart';
import 'package:insideout/features/alerts/alerts_page.dart';
import 'package:insideout/session/alerts.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';

import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:provider/provider.dart';

import '../project/_roadmap_tree_helpers.dart';

// What waits for the person (2026-12-26): urgent ones stand before the app
// until marked as read, the rest in the bell.
class _Api extends TreeApi {
  Map<String, dynamic> body = {};
  final calls = <String>[];
  bool offline = false;

  bool down = false;

  @override
  Future<Alerts> alerts() async {
    if (down) throw ApiException('down', status: 500);
    return Alerts.fromJson(body);
  }

  @override
  Future<void> refuseAccess(String id) async {
    calls.add('refuse $id');
    (body['quiet'] as List).removeWhere((n) => n['id'] == id);
  }

  @override
  Future<void> readAlert(String id, {int? eventRev}) async {
    if (offline) throw ApiException('down', status: 500);
    calls.add('read $id');
    if (id == 'late') {
      body['lateRead'] = true;
    } else {
      for (final n in [...?body['urgent'], ...?body['quiet']]) {
        if (n['id'] == id || (id == 'quiet' && n['kind'] != 'urgent')) {
          n['read'] = true;
        }
      }
    }
  }

  @override
  Future<({int applied, int skipped})> readAlertsBatch(
    String kind,
    List<({String id, int eventRev})> items,
  ) async {
    if (offline) throw ApiException('down', status: 500);
    calls.add('batch $kind ${items.length}');
    var applied = 0;
    for (final it in items) {
      for (final n in [...?body['quiet']]) {
        final matchesKind = kind == 'followed_update'
            ? n['kind'] == 'followed_update'
            : n['kind'] != 'urgent' && n['kind'] != 'followed_update';
        final rev = (n['eventRev'] as num?)?.toInt() ?? 1;
        if (n['id'] == it.id &&
            matchesKind &&
            rev == it.eventRev &&
            n['read'] != true) {
          n['read'] = true;
          applied++;
        }
      }
    }
    return (applied: applied, skipped: items.length - applied);
  }
  @override
  Future<void> sharePage(
    PageKind kind,
    String id,
    String userId,
    PageGrant grant, {
    String? noticeId,
  }) async => calls.add(
    'share ${kind.name} $id $userId ${grant.level}'
    '${noticeId != null ? ' notice:$noticeId' : ''}',
  );
}

Map<String, dynamic> _notice(String id, String kind, [String note = '']) => {
  'id': id,
  'kind': kind,
  'fromId': 'lee',
  'from': 'Lee',
  'to': 'Ana',
  'note': note,
  'page': {'kind': 'task', 'id': 'n-$id', 'title': 'Task $id'},
  'projectId': 'p1',
  'projectName': 'Shop',
  'createdAt': '2026-12-26T00:00:00Z',
  'read': false,
};

Finder _button(String label) => find.widgetWithText(BlockButton, label);

void main() {
  Future<(_Api, AlertsController, List<String>)> pump(
    WidgetTester tester,
    Map<String, dynamic> body, {
    Widget? child,
    bool down = false,
  }) async {
    final api = _Api()
      ..body = body
      ..down = down;
    final session = treeSession(api, userId: 'ana');
    final alerts = AlertsController(session);
    final went = <String>[];
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => child ?? const Scaffold(body: Text('the app')),
        ),
        GoRoute(
          path: '/alerts',
          builder: (_, s) => AlertsPage(taskId: s.uri.queryParameters['task']),
        ),
      ],
    );
    addTearDown(router.dispose);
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
        child: MaterialApp.router(
          builder: (_, c) => AlertsHost(onGo: went.add, child: c!),
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return (api, alerts, went);
  }

  testWidgets('urgent ones stand before the app until each is read', (
    tester,
  ) async {
    final (api, _, _) = await pump(tester, {
      'urgent': [_notice('a', 'urgent', 'The launch waits')],
      'late': [
        {
          'id': 'l',
          'title': 'Refunds',
          'status': 'pending',
          'projectId': 'p1',
          'projectName': 'Shop',
          'deadline': '2026-12-24',
          'daysLeft': -2,
        },
      ],
      'lateRead': false,
    });
    expect(find.text('Before you start'), findsOneWidget);
    expect(find.text('Lee: “The launch waits”'), findsOneWidget);
    expect(find.text('1 of your tasks is late'), findsOneWidget);

    // A failed write says so and keeps the alert.
    api.offline = true;
    await tester.tap(_button('Mark as read').first);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Task a'), findsOneWidget);
    expect(find.textContaining('Server'), findsOneWidget);
    api.offline = false;

    await tester.tap(_button('Mark as read').first);
    await tester.pump();
    await tester.pump();
    expect(find.text('Task a'), findsNothing);
    await tester.tap(_button('Mark as read'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Before you start'), findsNothing);
    expect(api.calls, ['read a', 'read late']);
  });

  testWidgets('opening one leaves a bar that brings it back', (tester) async {
    final (_, alerts, went) = await pump(tester, {
      'urgent': [_notice('a', 'urgent', 'Now')],
    });
    await tester.tap(_button('Open the task'));
    await tester.pump();
    expect(went, ['/alerts?task=n-a']);
    expect(find.text('Before you start'), findsNothing);
    await tester.tap(find.text('1 item needs your attention. Show it'));
    await tester.pump();
    expect(find.text('Before you start'), findsOneWidget);
    alerts.greet(false);
  });

  testWidgets('one that arrives during work waits in the bar', (tester) async {
    final (api, _, _) = await pump(tester, {});
    expect(find.text('the app'), findsOneWidget);
    api.body = {
      'urgent': [_notice('a', 'urgent', 'Now')],
    };
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(find.text('Before you start'), findsNothing);
    expect(find.text('1 item needs your attention. Show it'), findsOneWidget);
  });

  testWidgets('the bell lists the quiet ones and lets someone in', (
    tester,
  ) async {
    final (api, _, _) = await pump(tester, {
      'quiet': [
        _notice('q', 'accepted', '2027-01-04'),
        _notice('w', 'access_asked', 'I test it'),
      ],
    }, child: const AlertsPage());
    expect(
      find.text('Lee accepted the date you suggested, 2027-01-04.'),
      findsOneWidget,
    );
    expect(find.text('Lee asks to open this · I test it'), findsOneWidget);
    await tester.tap(_button('Let them view it'));
    await tester.pump();
    await tester.pump();
    await tester.tap(_button('Mark shown as read'));
    await tester.pump();
    await tester.pump();
    expect(_button('Mark shown as read'), findsNothing);
    expect(api.calls, ['share task n-w lee view notice:w', 'batch direct 2']);
  });

  testWidgets('a failed first read says so and can be tried again', (
    tester,
  ) async {
    final (api, _, _) = await pump(
      tester,
      {
        'quiet': [_notice('q', 'shared')],
      },
      child: const AlertsPage(),
      down: true,
    );
    expect(find.text('Nothing waits for you'), findsNothing);
    expect(find.textContaining('Server hiccup'), findsOneWidget);
    api.down = false;
    await tester.tap(_button('Retry'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Task q'), findsOneWidget);
  });

  testWidgets('access can be answered with not now', (tester) async {
    final (api, _, _) = await pump(tester, {
      'quiet': [_notice('w', 'access_asked')],
    }, child: const AlertsPage());
    await tester.tap(_button('Not now'));
    await tester.pump();
    await tester.pump();
    expect(api.calls, ['refuse w']);
    expect(find.text('Task w'), findsNothing);
  });

  testWidgets('a refusal has no title and leads nowhere', (tester) async {
    final (api, _, _) = await pump(tester, {
      'quiet': [
        _notice('r', 'access_refused')
          ..['page'] = {'kind': 'prd', 'id': 'x', 'title': ''},
      ],
    }, child: const AlertsPage());
    expect(find.text('Lee answered: not now.'), findsOneWidget);
    await tester.tap(find.text('A PRD you asked to open'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(AlertsPage), findsOneWidget);
    expect(api.calls, ['read r']);
  });

  testWidgets('the author reads what became of a review', (tester) async {
    await pump(tester, {
      'quiet': [
        _notice('y', 'review_approved'),
        _notice('n', 'review_rejected', 'No numbers.'),
      ],
    }, child: const AlertsPage());
    expect(find.text('Lee approved this PRD.'), findsOneWidget);
    expect(find.text('Lee rejected this PRD. · No numbers.'), findsOneWidget);
  });

  testWidgets('a handover shows its note, a hand-back is called that', (
    tester,
  ) async {
    await pump(tester, {
      'quiet': [
        _notice('h', 'assigned', 'Ask Mia first'),
        _notice('b', 'returned', 'On leave'),
      ],
    }, child: const AlertsPage());
    expect(find.textContaining('Ask Mia first'), findsOneWidget);
    expect(find.textContaining('handed this back to you'), findsOneWidget);
    expect(find.textContaining('On leave'), findsOneWidget);
  });
  testWidgets('a link to a task opens its details, and so does each alert', (tester) async {
    await pump(tester, {});
    final router = GoRouter.of(tester.element(find.text('the app')));
    router.go('/alerts?task=a1');
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Refunds')), findsWidgets);
    Navigator.of(tester.element(find.byType(Dialog))).pop();
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.toString(), '/alerts');
  });
  test('a task with a date to agree counts once', () {
    final both = Alerts.fromJson({
      'quiet': [_notice('a', 'assigned')],
      'answers': [{'id': 'n-a', 'title': 'Task a', 'status': 'pending', 'projectId': 'p1', 'projectName': 'Shop', 'deadline': '2026-12-30', 'agreement': {'by': 'lee', 'byId': 'lee', 'answer': 'agree'}}],
    });
    expect(both.count, 1);
  });
}
