import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/roadmap_node_card.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:provider/provider.dart';
import '_project_model_helpers.dart';

// rv4-COMP-02: the deadline picker sent the picked day's local midnight as a
// UTC instant (`picked.toUtc()`), and every deadline label shows the first ten
// characters of the UTC string (`isoDate`). In any zone ahead of UTC the local
// midnight of 2026-10-18 is the evening of 2026-10-17 in UTC, so the dialog,
// the card and the progress list read the day before the one that was picked.
//
// This drives the real edit dialog and its real date picker: pick a day, read
// what the dialog shows, save, read what was sent, and read it back the way
// the node card does. Run it where the bug lives, as the wave gate does:
//   TZ=Asia/Shanghai flutter test test/features/project/roadmap_deadline_tz_test.dart
// Run with TZ=Pacific/Auckland and TZ=America/Los_Angeles as well: noon UTC
// can be tomorrow locally, and midnight UTC can be yesterday.

class _Api extends ApiClient {
  _Api()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  /// The `deadline` of every PATCH, as it goes on the wire.
  final sent = <String?>[];

  // No workspaceId: the dialog skips the member lookup.
  @override
  Future<ProjectDetail> getProject(String id) async =>
      projectDetail({'id': id});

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
    sent.add(deadline);
    return _node(deadline);
  }
}

RoadmapNode _node(String? deadline) => RoadmapNode(
  canWrite: true,
  id: 'n1',
  projectId: 'p1',
  title: 'Ship it',
  description: '',
  status: 'pending',
  position: 0,
  deadline: deadline,
);

Widget _host(Session session, RoadmapNode node) => MultiProvider(
  providers: [
    ChangeNotifierProvider.value(value: session),
    ChangeNotifierProvider(
      create: (_) => Appearance(store: MemorySettingsStore(), locale: 'en-US'),
    ),
  ],
  child: MaterialApp(
    home: Scaffold(
      body: RoadmapNodeCard(
        projectId: 'p1',
        onReload: () async {},
        node: node,
        planWriter: true,
      ),
    ),
  ),
);

String _two(int n) => n.toString().padLeft(2, '0');

Future<void> _openEdit(
  WidgetTester tester,
  Session session,
  String? deadline,
) async {
  await tester.binding.setSurfaceSize(const Size(420, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_host(session, _node(deadline)));
  await tester.tap(find.byType(PopupMenuButton<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Edit').last);
  await tester.pumpAndSettle();
}

void main() {
  final year = DateTime.now().year;
  for (final deadline in [
    '$year-06-15T12:00:00Z',
    '$year-06-15T00:00:00Z',
    '${year - 4}-06-15T12:00:00Z',
    '${year + 5}-06-15T12:00:00Z',
  ]) {
    testWidgets('accepting the displayed deadline keeps $deadline', (
      tester,
    ) async {
      final api = _Api();
      final session = Session()
        ..ready = true
        ..api = api;
      await _openEdit(tester, session, deadline);

      final date = deadline.substring(0, 10);
      await tester.tap(find.widgetWithText(BlockButton, date));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(BlockButton, date), findsOneWidget);
      await tester.tap(find.widgetWithText(BlockButton, 'Save'));
      await tester.pumpAndSettle();
      expect(api.sent, isEmpty, reason: 'an unchanged day needs no PATCH');
    });
  }

  testWidgets('the picked deadline day is the day that is shown and sent', (
    tester,
  ) async {
    final api = _Api();
    final session = Session()
      ..ready = true
      ..api = api;
    await _openEdit(tester, session, null);

    // The picker opens on a week from now and OK picks that calendar day.
    final day = DateTime.now().add(const Duration(days: 7));
    final picked = '${day.year}-${_two(day.month)}-${_two(day.day)}';
    await tester.tap(find.widgetWithText(BlockButton, 'Set deadline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final button = tester.widget<BlockButton>(
      find.byWidgetPredicate(
        (w) => w is BlockButton && w.icon == Icons.event_outlined,
      ),
    );
    expect(button.label, picked, reason: 'the dialog shows the picked day');

    await tester.tap(find.widgetWithText(BlockButton, 'Save'));
    await tester.pumpAndSettle();

    final wire = api.sent.single!;
    expect(
      wire,
      matches(RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$')),
      reason: 'the server parses RFC3339 only',
    );
    expect(
      wire.substring(0, 10),
      picked,
      reason: 'the day on the wire is the picked day',
    );

    // What the server would return for that instant, on the node card.
    await tester.pumpWidget(_host(session, _node(wire)));
    expect(find.text(picked), findsOneWidget);
  });
}
