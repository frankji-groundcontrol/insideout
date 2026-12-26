import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/chrome/product_dock.dart';
import 'package:insideout/features/prd/versions_front_card.dart';
import 'package:insideout/features/prd/versions_page.dart';
import 'package:insideout/features/prd/versions_stack.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

/// The cards are as tall as what they say and the page is the one thing that
/// scrolls: a fixed 580px card with its own scroll cut the decision note and
/// the carried items off above an empty half page (pho10).
class _FakeApi extends ApiClient {
  _FakeApi()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  @override
  Future<PrdReadiness> prdReadiness(String id) async => PrdReadiness.fromJson({
    'audiences': {
      'decision': {
        'ready': false,
        // Far more gaps than a screen can show at once. The
        // section is unknown to the l10n tables on purpose: gapReason then
        // keeps the server's text, so every row carries its own marker.
        'gaps': [
          for (var i = 1; i <= 12; i++)
            {
              'section': 'appendix',
              'priority': 'must_clarify_now',
              'reason':
                  'decision gap $i of 12: the why-this, why-now argument a '
                  'decision maker needs before the investment can be decided '
                  'on, with room to spare',
            },
        ],
        'carryIntoCommit': const <String>[],
      },
    },
  });

  @override
  Future<List<PrdCommit>> listPrdCommits(String id) async => [
    PrdCommit.fromJson({
      'id': 'c1',
      'revision': 3,
      'name': 'Board review',
      'primaryAudience': 'decision',
      'createdAt': '2026-10-05T00:00:00Z',
      'unresolved': [
        for (var i = 1; i <= 20; i++)
          'ask legal about the retention clause · $i',
      ],
      'diff': {
        'counts': {'added': 1, 'changed': 1, 'removed': 0},
        'sections': {},
      },
    }),
  ];
}

void main() {
  testWidgets('long lists are read by scrolling the page, none is cut off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final session = Session()
      ..ready = true
      ..api = _FakeApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          ),
          ChangeNotifierProvider(create: (_) => LoopFocus()),
        ],
        child: const MaterialApp(
          home: VersionsContent(prdId: 'p1', canCommit: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byType(VersionsStack),
        matching: find.byType(Scrollable),
      ),
      findsOneWidget,
    );
    final card = find.byType(VersionFrontCard);
    await tester.scrollUntilVisible(card, 300);
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    final text = find.text('· ask legal about the retention clause · 20');
    expect(
      tester.getBottomLeft(text).dy,
      lessThan(tester.getBottomLeft(card).dy),
    );
    expect(
      tester.getBottomLeft(card).dy,
      lessThan(900 - ProductDock.height),
      reason: 'the end of the card clears the dock',
    );

    // Commit stays reachable whatever the lists did to the page.
    await tester.drag(find.byType(ListView), const Offset(0, 4000));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('commit-now')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('commit-now')));
    await tester.pumpAndSettle();
    expect(find.text('Commit this version'), findsOneWidget);
  });
}
