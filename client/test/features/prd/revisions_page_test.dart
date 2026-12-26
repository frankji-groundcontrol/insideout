import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/revisions_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/widgets/rich_markdown.dart';
import 'package:insideout/theme/block_focus.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:provider/provider.dart';

// Register 4.1 coverage: a failing snapshot must surface the localized
// error instead of failing silently, and the revision list must not
// change; a successful snapshot reloads the list.
class _FakeApi extends ApiClient {
  _FakeApi(this.revisions, {this.onCreate})
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  final List<PrdRevision> revisions;
  void Function(String? note)? onCreate;

  @override
  Future<List<PrdRevision>> listRevisions(String prdId) async => revisions;

  @override
  Future<void> createRevision(String id, {String? note}) async =>
      onCreate?.call(note);
}

PrdRevision _revision(int n) => PrdRevision(
  id: 'rev-$n',
  revision: n,
  createdAt: '2026-10-0${n}T00:00:00Z',
  note: 'snapshot $n',
  sections: const {'problem': 'text'},
);

Future<void> _pump(
  WidgetTester tester,
  _FakeApi api, {
  Size size = const Size(1400, 900),
}) async {
  final session = Session();
  session.ready = true;
  session.api = api;
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
      ],
      child: const MaterialApp(
        home: RevisionsContent(prdId: 'prd-1', canSnapshot: true),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('failed snapshot shows the error and keeps the list', (
    tester,
  ) async {
    final api = _FakeApi(
      [_revision(1)],
      onCreate: (_) {
        throw ApiException('boom', status: 500);
      },
    );
    await _pump(tester, api);
    expect(find.byKey(const Key('revision-row')), findsOneWidget);

    await tester.tap(find.byKey(const Key('revisions-snapshot')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'should not stick');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Server hiccup — try again'),
      ),
      findsOneWidget,
    );
    // The note is not lost.
    expect(find.text('should not stick'), findsOneWidget);
    expect(find.byKey(const Key('revision-row')), findsOneWidget);
    expect(find.text('snapshot 2'), findsNothing);
  });

  // R6.6: outside the row, the list cut the ring off.
  testWidgets('the focus ring of a row is inside it', (tester) async {
    await _pump(tester, _FakeApi([_revision(1)], onCreate: (_) {}));
    final row = find.byKey(const Key('revision-row'));
    final ring = find.descendant(
      of: row,
      matching: find.byWidgetPredicate(
        (w) => w is CustomPaint && w.foregroundPainter is CobaltFocusRing,
      ),
    );
    for (var i = 0; i < 20 && ring.evaluate().isEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    final painted = tester
        .getRect(ring)
        .inflate(CobaltFocusRing.gap + Cobalt.borderContainer);
    expect(tester.getRect(row).expandToInclude(painted), tester.getRect(row));
  });

  testWidgets('successful snapshot reloads the revision list', (tester) async {
    final revisions = [_revision(1)];
    final api = _FakeApi(
      revisions,
      onCreate: (note) {
        revisions.add(
          PrdRevision(
            id: 'rev-2',
            revision: 2,
            createdAt: '2026-10-06T00:00:00Z',
            note: note,
            sections: const {'problem': 'text'},
          ),
        );
      },
    );
    await _pump(tester, api);

    await tester.tap(find.byKey(const Key('revisions-snapshot')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'second snapshot');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('revision-row')), findsNWidgets(2));
    expect(find.text('second snapshot'), findsOneWidget);
  });

  // The error it avoids needs a browser: Flutter's menu for selected text.
  testWidgets('text that scrolls away stays built, wide and narrow', (
    tester,
  ) async {
    for (final size in const [Size(1400, 900), Size(390, 844)]) {
      await _pump(
        tester,
        _FakeApi([
          PrdRevision(
            id: 'rev-1',
            revision: 1,
            createdAt: '2026-10-01T00:00:00Z',
            sections: {for (final k in prdSectionKeys) k: '$k line\n\n' * 40},
          ),
        ]),
        size: size,
      );
      expect(
        find.byType(RichMarkdown, skipOffstage: false),
        findsNWidgets(prdSectionKeys.length),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
