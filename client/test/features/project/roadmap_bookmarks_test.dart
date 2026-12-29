import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/roadmap_bookmarks_bar.dart';
import 'package:insideout/features/project/roadmap_node_card.dart';
import 'package:insideout/features/project/roadmap_step_box.dart';
import 'package:insideout/features/project/roadmap_window_layer.dart';
import 'package:insideout/l10n/en_alerts.dart';
import 'package:insideout/l10n/zh_alerts.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/bookmarks.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

class _FakeApi extends ApiClient {
  _FakeApi(this.items)
    : super(
        baseUrl: 'http://test',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (_, _) async {},
        clearTokens: () async {},
      );

  List<RoadmapBookmark> items;
  Future<List<RoadmapBookmark>> Function()? onList;
  final added = <String>[];
  final removed = <String>[];

  @override
  Future<List<RoadmapBookmark>> listBookmarks() =>
      onList != null ? onList!() : Future.value(items);

  @override
  Future<void> addBookmark(String nodeId) async {
    added.add(nodeId);
    if (!items.any((b) => b.id == nodeId)) {
      items = [
        ...items,
        RoadmapBookmark(
          read: RoadmapNodeRead(
            node: _node(nodeId, 'Added $nodeId'),
            ancestors: const [],
            projectId: 'p1',
            projectName: 'Core',
          ),
        ),
      ];
    }
  }

  @override
  Future<void> removeBookmark(String nodeId) async {
    removed.add(nodeId);
    items = items.where((b) => b.id != nodeId).toList();
  }
}

RoadmapNode _node(String id, String title, {String? parentId}) => RoadmapNode(
  id: id,
  projectId: 'p1',
  parentId: parentId,
  title: title,
  description: '',
  status: 'in_progress',
  position: 0,
);

Session _session(_FakeApi api) => Session()
  ..api = api
  ..user = UserProfile(
    id: 'u1',
    username: 'alice',
    email: 'alice@example.com',
    bio: '',
    keywords: const [],
  );

Widget _wrap({
  required Widget child,
  required Session session,
  required BookmarksController bookmarks,
}) => MultiProvider(
  providers: [
    ChangeNotifierProvider.value(value: session),
    ChangeNotifierProvider.value(value: bookmarks),
    ChangeNotifierProvider(create: (_) => Appearance()),
  ],
  child: MaterialApp(
    theme: cobaltTheme(Cobalt.light, brightness: Brightness.light),
    home: Scaffold(body: child),
  ),
);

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

  test('parentless root bookmarks keep distinct node paths', () {
    final r1 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: _node('r1', 'Goal A'),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    final r2 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: _node('r2', 'Goal B'),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    expect(r1.path, '/projects/p1/roadmap/r1');
    expect(r2.path, '/projects/p1/roadmap/r2');
    expect(r1.path, isNot(r2.path));
  });

  test('stale GET cannot restore a bookmark removed afterward', () async {
    final stale = Completer<List<RoadmapBookmark>>();
    final b1 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: _node('n1', 'Frontend'),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    final api = _FakeApi([b1]);
    var call = 0;
    api.onList = () {
      call++;
      if (call == 1) return stale.future;
      return Future.value(api.items);
    };
    final session = _session(api);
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
    final api = _FakeApi(const [])..onList = () => pending.future;
    final session = _session(api);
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

  testWidgets('branch cards drill straight in; leaf cards open window', (
    tester,
  ) async {
    final drilled = <String>[];
    final tapped = <String>[];
    final api = _FakeApi(const []);
    final session = _session(api);
    final bookmarks = BookmarksController(session);
    addTearDown(bookmarks.dispose);

    await tester.pumpWidget(
      _wrap(
        session: session,
        bookmarks: bookmarks,
        child: RoadmapWindowScope(
          tap: tapped.add,
          open: (_) {},
          drill: drilled.add,
          changes: ChangeNotifier(),
          child: Column(
            children: [
              RoadmapStepBox(
                projectId: 'p1',
                node: _node('b1', 'Frontend Branch'),
                inside: 3,
              ),
              RoadmapStepBox(
                projectId: 'p1',
                node: _node('l1', 'Leaf Task', parentId: 'b1'),
                inside: 0,
              ),
              RoadmapNodeCard(
                projectId: 'p1',
                node: _node('b2', 'Backend Branch'),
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
    expect(drilled, ['b1', 'b2']);
    expect(tapped, ['l1']);
  });

  testWidgets('RoadmapBookmarksBar shows chips and navigates on tap', (
    tester,
  ) async {
    final b1 = RoadmapBookmark(
      read: RoadmapNodeRead(
        node: _node('n1', 'Frontend', parentId: 'root'),
        ancestors: const [RoadmapNodeRef(id: 'root', title: 'Company')],
        projectId: 'p1',
        projectName: 'Core',
      ),
    );
    final api = _FakeApi([b1]);
    final session = _session(api);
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
            body: RoadmapBookmarksBar(projectId: 'p1', rootId: null),
          ),
        ),
        GoRoute(
          path: '/projects/p1/roadmap/n1',
          builder: (_, state) {
            navigated = state.uri.path;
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
    expect(navigated, '/projects/p1/roadmap/n1');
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

  test('failed add after invalidating GET clears loading flag', () async {
    final stale = Completer<List<RoadmapBookmark>>();
    final api = _FailingAddApi(stale.future);
    final session = _session(api);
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
}

class _FailingAddApi extends _FakeApi {
  _FailingAddApi(this._future) : super(const []);
  final Future<List<RoadmapBookmark>> _future;

  @override
  Future<List<RoadmapBookmark>> listBookmarks() => _future;

  @override
  Future<void> addBookmark(String nodeId) async =>
      throw Exception('network down');
}
