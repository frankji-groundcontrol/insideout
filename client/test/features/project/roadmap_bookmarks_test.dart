import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/roadmap_bookmarks_bar.dart';
import 'package:insideout/features/project/roadmap_node_card.dart';
import 'package:insideout/features/project/roadmap_step_box.dart';
import 'package:insideout/features/project/roadmap_window_layer.dart';
import 'package:insideout/l10n/en_alerts.dart';
import 'package:insideout/l10n/zh_alerts.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/bookmarks.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

import '_bookmarks_test_helpers.dart';

void main() {
  test('followed_update alert strings exist in both English and Chinese', () {
    for (final key in [
      'alerts.followed_update',
      'alerts.followed_update.added',
      'alerts.followed_update.owner',
      'alerts.followed_update.deadline',
      'alerts.followed_update.status:locked',
      'alerts.followed_update.status:pending',
      'alerts.followed_update.status:in_progress',
      'alerts.followed_update.status:done',
      'alerts.followed_update.status:validated',
    ]) {
      expect(enAlerts[key], isNotNull, reason: 'missing en $key');
      expect(zhAlerts[key], isNotNull, reason: 'missing zh $key');
    }
  });

  test('parentless root bookmarks keep distinct node paths and views', () {
    final r1 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: bookmarkNode('r1', 'Goal A'),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    final r2 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: bookmarkNode('r2', 'Goal B'),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    expect(r1.path, '/projects/p1/roadmap/r1');
    expect(r1.pathWithView('canvas'), '/projects/p1/roadmap/r1?view=canvas');
    expect(r2.path, '/projects/p1/roadmap/r2');
    expect(r1.path, isNot(r2.path));
  });

  test('stale GET cannot restore a bookmark removed afterward', () async {
    final stale = Completer<List<RoadmapBookmark>>();
    final b1 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: bookmarkNode('n1', 'Frontend'),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    final api = FakeBookmarksApi([b1]);
    var call = 0;
    api.onList = () {
      call++;
      if (call == 1) return stale.future;
      return Future.value(api.items);
    };
    final session = bookmarkSession(api);
    final bookmarks = BookmarksController(session);
    addTearDown(bookmarks.dispose);

    final pendingRefresh = bookmarks.refresh();
    await bookmarks.remove('n1');
    stale.complete([b1]);
    await pendingRefresh;

    expect(bookmarks.contains('n1'), isFalse);
    expect(bookmarks.items, isEmpty);
    expect(api.removed, ['n1']);
  });

  test('disposing during in-flight refresh does not notify listeners', () async {
    final pending = Completer<List<RoadmapBookmark>>();
    final api = FakeBookmarksApi(const [])..onList = () => pending.future;
    final session = bookmarkSession(api);
    final bookmarks = BookmarksController(session);
    var calls = 0;
    bookmarks.addListener(() => calls++);

    final f = bookmarks.refresh();
    final before = calls;
    bookmarks.dispose();
    pending.complete(const []);
    await f;
    expect(calls, before);
  });

  testWidgets('card bodies open window immediately; branch chevrons drill in', (
    tester,
  ) async {
    final drilled = <String>[];
    final opened = <String>[];
    final api = FakeBookmarksApi(const []);
    final session = bookmarkSession(api);
    final bookmarks = BookmarksController(session);
    addTearDown(bookmarks.dispose);

    await tester.pumpWidget(
      wrapBookmarkWidget(
        session: session,
        bookmarks: bookmarks,
        child: RoadmapWindowScope(
          tap: opened.add,
          open: opened.add,
          drill: drilled.add,
          changes: ChangeNotifier(),
          child: Column(
            children: [
              RoadmapStepBox(
                projectId: 'p1',
                node: bookmarkNode('b1', 'Frontend Branch'),
                inside: 3,
              ),
              RoadmapStepBox(
                projectId: 'p1',
                node: bookmarkNode('l1', 'Leaf Task', parentId: 'b1'),
                inside: 0,
              ),
              RoadmapNodeCard(
                projectId: 'p1',
                node: bookmarkNode('b2', 'Backend Branch'),
                onReload: () async {},
                descendants: 2,
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Frontend Branch'));
    await tester.tap(find.text('Leaf Task'));
    await tester.tap(find.text('Backend Branch'));
    expect(opened, ['b1', 'l1', 'b2']);
    expect(drilled, isEmpty);

    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await tester.tap(find.byIcon(Icons.chevron_right).last);
    expect(drilled, ['b1', 'b2']);
  });

  testWidgets('RoadmapBookmarksBar shows chips and navigates on tap', (
    tester,
  ) async {
    final b1 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: bookmarkNode('n1', 'Frontend', parentId: 'root'),
        ancestors: const [RoadmapNodeRef(id: 'root', title: 'Company')],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    final api = FakeBookmarksApi([b1]);
    final session = bookmarkSession(api);
    final bookmarks = BookmarksController(session);
    addTearDown(bookmarks.dispose);
    await bookmarks.refresh();

    String? navigated;
    final router = GoRouter(
      initialLocation: '/projects/p1/roadmap',
      routes: [
        GoRoute(
          path: '/projects/p1/roadmap',
          builder: (_, _) => const Scaffold(
            body: RoadmapBookmarksBar(
              projectId: 'p1',
              rootId: null,
              view: 'canvas',
            ),
          ),
        ),
        GoRoute(
          path: '/projects/p1/roadmap/n1',
          builder: (_, state) {
            navigated = state.uri.toString();
            return const Scaffold(body: Text('Frontend Tree'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: bookmarks),
          ChangeNotifierProvider(create: (_) => Appearance()),
        ],
        child: MaterialApp.router(
          theme: cobaltTheme(Cobalt.light, brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Frontend'), findsOneWidget);
    await tester.tap(find.text('Frontend'));
    await tester.pumpAndSettle();
    expect(navigated, '/projects/p1/roadmap/n1?view=canvas');
  });

  test('Notice.eventRev updates Alerts.mark when revised in place', () {
    Notice makeNotice(int rev) => Notice.fromJson({
      'id': 'n-1',
      'kind': 'followed_update',
      'fromId': 'u-1',
      'from': 'Alice',
      'to': 'Bob',
      'note': 'status:done',
      'page': {'kind': 'task', 'id': 't-1', 'title': 'Task'},
      'createdAt': '2026-12-29T00:00:00Z',
      'read': false,
      'eventRev': rev,
    });
    final a1 = Alerts(quiet: [makeNotice(1)]);
    final a2 = Alerts(quiet: [makeNotice(2)]);
    expect(a1.quiet.first.eventRev, 1);
    expect(a2.quiet.first.eventRev, 2);
    expect(a1.mark, isNot(a2.mark));
  });

  test('Alerts counts hiddenFollowedUnread in bell badge and mark', () {
    final a1 = Alerts(hiddenFollowedUnread: 5);
    final a2 = Alerts(hiddenFollowedUnread: 6);
    expect(a1.count, 5);
    expect(a2.count, 6);
    expect(a1.mark, isNot(a2.mark));
  });

  test('failed add after invalidating GET clears loading flag', () async {
    final stale = Completer<List<RoadmapBookmark>>();
    final api = FailingAddBookmarksApi(stale.future);
    final session = bookmarkSession(api);
    final bookmarks = BookmarksController(session);
    addTearDown(bookmarks.dispose);

    final pendingGet = bookmarks.refresh();
    expect(bookmarks.loading, isTrue);
    await expectLater(bookmarks.add('n1'), throwsException);
    expect(bookmarks.loading, isFalse);
    expect(bookmarks.isPending('n1'), isFalse);
    stale.complete(const []);
    await pendingGet;
    expect(bookmarks.loading, isFalse);
  });

  test('SSE GET started during DELETE cannot resurrect deleted bookmark', () async {
    final b1 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: bookmarkNode('n1', 'Frontend'),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    final midWriteGet = Completer<List<RoadmapBookmark>>();
    final trailingGet = Completer<List<RoadmapBookmark>>();
    final deleteGate = Completer<void>();
    var listCalls = 0;
    final api = FakeBookmarksApi([b1]);
    api.onList = () {
      listCalls++;
      if (listCalls == 2) return midWriteGet.future;
      if (listCalls == 3) return trailingGet.future;
      return Future.value(api.items);
    };
    api.onRemove = (_) => deleteGate.future;
    final session = bookmarkSession(api);
    final bookmarks = BookmarksController(session);
    addTearDown(bookmarks.dispose);
    await Future<void>.delayed(Duration.zero);

    final rm = bookmarks.remove('n1');
    final sseGet = bookmarks.refresh();
    deleteGate.complete();
    await rm;
    // Stale GET started mid-DELETE returns the old snapshot AFTER DELETE dropped
    // overlay while trailing GET #3 is still pending (cannot mask resurrection).
    midWriteGet.complete([b1]);
    await sseGet;
    await Future<void>.delayed(Duration.zero);

    expect(bookmarks.contains('n1'), isFalse);
    expect(bookmarks.items, isEmpty);
    trailingGet.complete(const []);
    await Future<void>.delayed(Duration.zero);
    expect(bookmarks.contains('n1'), isFalse);
  });
}
