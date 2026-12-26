import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/revisions_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

PrdRevision _rev(int n, String goals, {String? note, String title = 'Plan'}) =>
    PrdRevision(
      id: 'r$n',
      revision: n,
      title: title,
      createdAt: '2026-10-0${n}T00:00:00Z',
      note: note,
      sections: {'goals': goals, 'users': 'Everyone'},
    );

Prd _prd(String goals, {String access = 'edit', String status = 'draft'}) =>
    Prd(
      id: 'prd-1',
      workspaceId: 'ws',
      title: 'Plan',
      sections: {'goals': goals, 'users': 'Everyone'},
      status: status,
      access: access,
      currentRevision: 3,
      updatedAt: goals,
    );

class _Api extends ApiClient {
  _Api()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  var revisions = [
    _rev(3, 'Ship it in July'),
    _rev(2, 'Ship it in June'),
    _rev(1, 'Ship it in May', title: 'First plan'),
  ];
  final restored = <int>[];
  Object? fails;

  @override
  Future<List<PrdRevision>> listRevisions(String prdId) async => revisions;

  @override
  Future<Prd> restoreRevision(String id, int revision) async {
    restored.add(revision);
    if (fails case final error?) throw error;
    revisions = [
      _rev(5, 'Ship it in June', note: 'Restored revision 2'),
      _rev(4, 'Ship it now', note: 'Before restoring revision 2'),
      ...revisions,
    ];
    return _prd('Ship it in June');
  }
}

Future<_Api> _open(
  WidgetTester tester, {
  Prd? prd,
  int? revision,
  String locale = 'en-US',
  Size size = const Size(1400, 1000),
  Brightness brightness = Brightness.light,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final api = _Api();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(
          value: Session()
            ..ready = true
            ..api = api,
        ),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: locale),
        ),
      ],
      child: MaterialApp(
        theme: cobaltTheme(
          brightness == Brightness.dark ? Cobalt.dark : Cobalt.light,
          brightness: brightness,
        ),
        home: RevisionsContent(
          prdId: 'prd-1',
          canSnapshot: true,
          prd: prd ?? _prd('Ship it now'),
          revision: revision,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

Future<void> _against(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const Key('revision-against')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Finder _said(String label) => find.bySemanticsLabel(label);

void main() {
  testWidgets('a revision opens beside the one before it', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(find.text('Revision 2 → Revision 3'), findsOneWidget);
    // In words too, for whoever does not see the marks.
    expect(find.text('− Removed'), findsOneWidget);
    expect(find.text('+ Added'), findsOneWidget);
    expect(
      _said('Removed: June. In this text: Ship it in June'),
      findsOneWidget,
    );
    expect(_said('Added: July. In this text: Ship it in July'), findsOneWidget);
    expect(find.textContaining('No change in: Background'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('any two compare, the older one first, and the text now', (
    tester,
  ) async {
    await _open(tester);
    await _against(tester, 'Compare with revision 1');
    expect(find.text('Revision 1 → Revision 3'), findsOneWidget);
    expect(find.text('Title'), findsOneWidget); // it changed as well

    await tester.tap(find.text('Revision 2'));
    await tester.pumpAndSettle();
    expect(find.text('Revision 1 → Revision 2'), findsOneWidget);
    await _against(tester, 'Compare with revision 3');
    expect(find.text('Revision 2 → Revision 3'), findsOneWidget);
    await _against(tester, 'Compare with the text now');
    expect(find.text('Revision 2 → The text now'), findsOneWidget);

    await _against(tester, 'Just the text');
    expect(find.textContaining('→'), findsNothing);
    expect(find.textContaining('Ship it in June'), findsOneWidget);
  });

  testWidgets('a link to a revision opens its text', (tester) async {
    await _open(tester, revision: 2);
    expect(find.textContaining('→'), findsNothing);
    expect(find.textContaining('Ship it in June'), findsOneWidget);
  });

  testWidgets('restoring asks, and shows the new revision', (tester) async {
    final api = await _open(
      tester,
      prd: _prd('Ship it now', status: 'approved'),
    );
    await tester.tap(find.text('Revision 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('revision-restore')));
    await tester.pumpAndSettle();
    expect(find.textContaining('It goes back to draft'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.restored, isEmpty);

    await tester.tap(find.byKey(const Key('revision-restore')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(api.restored, [2]);
    expect(find.text('Restored revision 2'), findsOneWidget);
    expect(find.text('Revision 4 → Revision 5'), findsOneWidget);
    expect(find.text('This is the text of the PRD now.'), findsOneWidget);
    expect(find.byKey(const Key('revision-restore')), findsNothing);
  });

  testWidgets('a refused restore says why and changes nothing', (tester) async {
    final api = await _open(tester);
    api.fails = ApiException('changed', status: 409);
    await tester.tap(find.byKey(const Key('revision-restore')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(find.text('Restore revision 3?'), findsOneWidget);
    expect(find.textContaining('refresh and try again'), findsOneWidget);
    expect(find.text('Revision 5'), findsNothing);
  });

  testWidgets('a reader compares and cannot restore', (tester) async {
    await _open(tester, prd: _prd('Ship it now', access: 'view'));
    expect(find.text('Revision 2 → Revision 3'), findsOneWidget);
    expect(find.byKey(const Key('revision-restore')), findsNothing);
  });

  testWidgets('fits a phone, in Chinese and in the dark', (tester) async {
    await _open(
      tester,
      locale: 'zh-CN',
      size: const Size(390, 1400),
      brightness: Brightness.dark,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('− 删除'), findsOneWidget);
    expect(find.text('恢复这次修订'), findsOneWidget);
  });
}
