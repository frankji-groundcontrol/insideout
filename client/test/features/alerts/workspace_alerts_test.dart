import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/alerts/alerts_page.dart';
import 'package:insideout/session/alerts.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

import '../project/_roadmap_tree_helpers.dart';

// What happened to the reader's place in a workspace.
class _Api extends TreeApi {
  final read = <String>[];

  @override
  Future<Alerts> alerts() async => Alerts.fromJson({
    'quiet': [
      _about('removed', ''),
      _about('workspace_deleted', ''),
      _about('made_member', 'w1'),
      _about('workspace_given', 'w2', from: ''),
    ],
  });

  @override
  Future<void> readAlert(String id, {int? eventRev}) async => read.add(id);
}

Map<String, dynamic> _about(String kind, String id, {String from = 'Lee'}) => {
  'id': kind,
  'kind': kind,
  'fromId': 'lee',
  'from': from,
  'to': 'Ana',
  'page': {'kind': 'workspace', 'id': id, 'title': 'Shop $kind'},
  'createdAt': '2026-12-26T00:00:00Z',
  'read': false,
};

void main() {
  testWidgets('a message about a workspace leads there while it is open', (
    tester,
  ) async {
    final api = _Api();
    final session = treeSession(api, userId: 'ana');
    final alerts = AlertsController(session);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const AlertsPage()),
        GoRoute(
          path: '/workspace/:id',
          builder: (_, s) => Text('workspace ${s.pathParameters['id']}'),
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
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.text(
        'Someone who deleted their account made you the owner of this workspace.',
      ),
      findsOneWidget,
    );
    expect(alerts.now.count, 4);

    for (final closed in ['removed', 'workspace_deleted']) {
      await tester.tap(find.text('Shop $closed'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(AlertsPage), findsOneWidget);
    }
    await tester.tap(find.text('Shop made_member'));
    await tester.pump();
    await tester.pump();
    expect(find.text('workspace w1'), findsOneWidget);
    expect(api.read, ['removed', 'workspace_deleted', 'made_member']);
  });
}
