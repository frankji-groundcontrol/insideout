import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/workspace/time_zone_card.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

import '../project/_roadmap_tree_helpers.dart';

class _Api extends TreeApi {
  final zones = <String>[];

  @override
  Future<void> setWorkspaceTimeZone(Workspace ws, String zone) async =>
      zones.add('${ws.id} $zone');
}

void main() {
  Future<_Api> pump(WidgetTester tester, {required bool canEdit}) async {
    final api = _Api();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<Session>.value(value: treeSession(api)),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: TimeZoneCard(
              workspace: Workspace.fromJson({
                'id': 'w1',
                'title': 'Shop',
                'description': '',
                'code': 'c',
                'status': 'active',
                'memberCount': 1,
                'myRole': 'admin',
                'createdAt': '2026-12-26T00:00:00Z',
                'timeZone': 'UTC',
                'canEdit': canEdit,
              }),
              device: 'Asia/Shanghai',
              onChanged: () async {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Time zone: UTC'), findsOneWidget);
    return api;
  }

  testWidgets('an admin takes over their own zone', (tester) async {
    final api = await pump(tester, canEdit: true);
    await tester.tap(find.text('Use Asia/Shanghai'));
    await tester.pumpAndSettle();
    expect(api.zones, ['w1 Asia/Shanghai']);
  });

  testWidgets('anyone else only reads it', (tester) async {
    await pump(tester, canEdit: false);
    expect(find.text('Use Asia/Shanghai'), findsNothing);
  });
}
