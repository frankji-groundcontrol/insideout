import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/history_access.dart';
import 'package:insideout/features/prd/revisions_table.dart';
import 'package:insideout/features/prd/versions_stack.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

Future<void> _phone(WidgetTester tester, Widget content) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Appearance(store: MemorySettingsStore(), locale: 'en-US'),
      child: MaterialApp(home: Scaffold(body: content)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('only authors can snapshot, workspace admins may also commit', () {
    final prd = Prd(
      id: 'prd',
      workspaceId: 'ws',
      title: 'Plans',
      sections: {},
      status: 'draft',
      currentRevision: 2,
      updatedAt: '2026-12-26',
      authorId: 'author',
      access: 'manage',
    );
    expect(HistoryAction.snapshot.allowed('author', prd), isTrue);
    expect(HistoryAction.commit.allowed('author', prd), isTrue);
    expect(
      HistoryAction.snapshot.allowed('other', prd, role: 'admin'),
      isFalse,
    );
    expect(HistoryAction.commit.allowed('other', prd, role: 'admin'), isTrue);
    for (final action in HistoryAction.values) {
      expect(action.allowed('other', prd, role: 'member'), isFalse);
      expect(action.allowed('other', prd), isFalse);
    }
  });

  testWidgets('a phone reader can open the oldest of five committed versions', (
    tester,
  ) async {
    final versions = [
      for (var n = 5; n > 0; n--)
        PrdCommit(
          id: 'c$n',
          revision: n * 2,
          name: 'Release $n',
          changeSummary: 'Changes in release $n',
          primaryAudience: 'decision',
          createdAt: '2026-10-0${n}T00:00:00Z',
        ),
    ];
    var selected = versions.first;
    await _phone(
      tester,
      StatefulBuilder(
        builder: (_, update) => VersionsStack(
          prdId: 'prd',
          commits: versions,
          selected: selected,
          readiness: null,
          audience: 'decision',
          onSelect: (id) =>
              update(() => selected = versions.singleWhere((c) => c.id == id)),
          onAudience: (_) {},
          onCommit: null,
        ),
      ),
    );
    expect(find.byKey(const Key('commit-now')), findsNothing);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Release 1').last);
    await tester.pumpAndSettle();
    expect(find.text('Version 1 of 5'), findsOneWidget);
    expect(find.text('Changes in release 1'), findsOneWidget);
    expect(find.text('Changes in release 5'), findsNothing);
  });

  testWidgets('a reader can inspect a revision without a snapshot action', (
    tester,
  ) async {
    final revision = PrdRevision(
      id: 'r',
      revision: 3,
      note: 'Review notes',
      createdAt: '2026-10-01T00:00:00Z',
    );
    await _phone(
      tester,
      RevisionsTable(
        revisions: [revision],
        selected: revision,
        onSelect: (_) {},
        onSnapshot: null,
      ),
    );
    expect(find.byKey(const Key('revisions-snapshot')), findsNothing);
    expect(find.text('Review notes'), findsOneWidget);
  });
}
