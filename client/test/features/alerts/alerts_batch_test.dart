import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/alerts/alerts_page.dart';
import 'package:insideout/session/alerts.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/bookmarks.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

import '../project/_bookmarks_test_helpers.dart';

class _BatchApi extends FakeBookmarksApi {
  _BatchApi(super.items);
  Map<String, dynamic> body = {};
  final batchSizes = <(String, int)>[];
  bool failMuteStale = false;
  (String, String?, int?)? lastMute;

  @override
  Future<Alerts> alerts() async => Alerts.fromJson(body);

  @override
  Future<({int applied, int skipped})> readAlertsBatch(
    String kind,
    List<({String id, int eventRev})> items,
  ) async {
    batchSizes.add((kind, items.length));
    for (final it in items) {
      for (final n in [...?body['quiet']]) {
        if (n['id'] == it.id) n['read'] = true;
      }
    }
    return (applied: items.length, skipped: 0);
  }

  @override
  Future<void> setBookmarkNotifyMode(
    String nodeId,
    String notifyMode, {
    String? noticeId,
    int? eventRev,
  }) async {
    lastMute = (nodeId, noticeId, eventRev);
    if (failMuteStale) {
      throw ApiException('stale', status: 409, code: 'notice_changed');
    }
    return super.setBookmarkNotifyMode(
      nodeId,
      notifyMode,
      noticeId: noticeId,
      eventRev: eventRev,
    );
  }
}

Map<String, dynamic> _q(String id, String kind, {int rev = 1, String? via}) => {
  'id': id,
  'kind': kind,
  'fromId': 'lee',
  'from': 'Lee',
  'to': 'Ana',
  'note': '',
  'page': {'kind': 'task', 'id': 'n-$id', 'title': 'Task $id'},
  'projectId': 'p1',
  'projectName': 'Shop',
  'createdAt': '2026-12-26T00:00:00Z',
  'read': false,
  'eventRev': rev,
  if (via != null)
    'eventDetail': {'op': 'update', 'viaNodeId': via, 'viaTitle': 'Parent'},
};

void main() {
  Future<(_BatchApi, AlertsController)> pump(
    WidgetTester tester,
    Map<String, dynamic> body, {
    bool failMuteStale = false,
  }) async {
    final api = _BatchApi(const [])
      ..body = body
      ..failMuteStale = failMuteStale;
    final session = Session()
      ..api = api
      ..user = UserProfile(
        id: 'u1',
        username: 'Ana',
        email: 'ana@example.com',
        bio: '',
        keywords: const [],
      );
    final alerts = AlertsController(session);
    final bookmarks = BookmarksController(session);
    addTearDown(bookmarks.dispose);
    final router = GoRouter(
      initialLocation: '/alerts',
      routes: [
        GoRoute(path: '/alerts', builder: (_, _) => const AlertsPage()),
        GoRoute(
          path: '/projects/:pid/roadmap/:nid',
          builder: (_, _) => const Scaffold(body: Text('roadmap')),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider.value(value: alerts),
          ChangeNotifierProvider.value(value: bookmarks),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          ),
          ChangeNotifierProvider(create: (_) => LoopFocus()),
        ],
        child: MaterialApp.router(
          theme: cobaltTheme(Cobalt.light, brightness: Brightness.light),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (api, alerts);
  }

  testWidgets('chunks 105 direct alerts into 100 + 5 requests', (tester) async {
    final (api, alerts) = await pump(tester, {
      'quiet': [for (var i = 0; i < 105; i++) _q('d$i', 'shared')],
    });
    await tester.tap(find.widgetWithText(BlockButton, 'Mark shown as read'));
    await tester.pumpAndSettle();
    expect(api.batchSizes, [('direct', 100), ('direct', 5)]);
    alerts.dispose();
  });

  testWidgets(
    'mixed Direct/Following renders hidden banner and forwards noticeId/rev on Stop alerts',
    (tester) async {
      final (api, alerts) = await pump(tester, {
        'hiddenFollowedUnread': 7,
        'quiet': [
          _q('d1', 'shared'),
          _q('f1', 'followed_update', rev: 4, via: 'root1'),
        ],
      }, failMuteStale: true);
      expect(find.textContaining('+7 older unread'), findsOneWidget);
      final stopBtn = find.widgetWithText(BlockButton, 'Stop alerts');
      await tester.ensureVisible(stopBtn);
      await tester.pumpAndSettle();
      await tester.tap(stopBtn);
      await tester.pumpAndSettle();
      expect(api.lastMute, ('root1', 'f1', 4));
      // Stale 409 must NOT toast "Stopped alerts for this branch.".
      expect(find.text('Stopped alerts for this branch.'), findsNothing);
      alerts.dispose();
    },
  );
}
