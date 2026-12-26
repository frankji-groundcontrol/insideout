import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/workspace/ideas_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:provider/provider.dart';

// Capturing on a slow connection, a thought longer than a title, and finding
// one idea among many.
class _Api extends ApiClient {
  _Api(this.ideas)
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  final List<Idea> ideas;

  /// While set, a capture waits on it.
  Completer<void>? gate;

  @override
  Future<List<Idea>> listIdeas(String workspaceId) async => ideas;

  @override
  Future<List<Project>> listProjects(String workspaceId) async => [];

  @override
  Future<Idea> createIdea(String ws, String title, String content) async {
    await gate?.future;
    ideas.add(_idea('i${ideas.length}', title, content: content));
    return ideas.last;
  }
}

Finder _card(String title) =>
    find.textContaining(RegExp(title, caseSensitive: false));

Idea _idea(String id, String title, {String content = '', String? prdId}) =>
    Idea.fromJson({
      'id': id,
      'workspaceId': 'ws1',
      'authorId': 'u1',
      'title': title,
      'content': content,
      'status': prdId == null ? 'inbox' : 'converted',
      'prdId': prdId,
      'createdAt': '2026-10-01T00:00:00Z',
      'updatedAt': '2026-10-01T00:00:00Z',
    });

Future<void> _pump(WidgetTester tester, _Api api) async {
  await tester.binding.setSurfaceSize(const Size(1400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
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
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
        ChangeNotifierProvider(create: (_) => LoopFocus()),
      ],
      child: const MaterialApp(home: IdeasPage(workspaceId: 'ws1')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a second click or Enter while capturing adds no second idea', (
    tester,
  ) async {
    final api = _Api([])..gate = Completer<void>();
    await _pump(tester, api);

    await tester.enterText(find.byType(TextField), 'Gift cards');
    await tester.tap(find.text('Capture'));
    await tester.tap(find.text('Capture'));
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(
      tester
          .widget<BlockButton>(find.widgetWithText(BlockButton, 'Capture'))
          .busy,
      isTrue,
    );
    api.gate!.complete();
    await tester.pumpAndSettle();
    expect(api.ideas.map((i) => i.title), ['Gift cards']);
  });

  testWidgets('a thought too long for a title goes whole into the text', (
    tester,
  ) async {
    final api = _Api([]);
    await _pump(tester, api);
    final long = 'word ' * 60;
    await tester.enterText(find.byType(TextField), long);
    await tester.tap(find.text('Capture'));
    await tester.pumpAndSettle();
    expect(api.ideas.single.content, long.trim());
    expect(api.ideas.single.title, '${('word ' * 15).trim()}…');
    expect(
      tester.widget<Text>(find.textContaining('WORD WORD')).maxLines,
      3,
      reason: 'a title never stretches the row',
    );

    for (final (text, title) in [
      ('Gift cards for regulars. ${'word ' * 20}', 'Gift cards for regulars'),
      ('Sell gift cards? ${'word ' * 20}', 'Sell gift cards?'),
      ('给常客的礼品卡，收银台能查余额。${'很长的说明' * 20}', '给常客的礼品卡，收银台能查余额'),
      ('Short thought. It fits.', 'Short thought. It fits.'),
    ]) {
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.text('Capture'));
      await tester.pumpAndSettle();
      expect(api.ideas.last.title, title);
      expect(api.ideas.last.content, title == text ? '' : text.trim());
    }
  });

  testWidgets('a captured idea shows although a search was on', (tester) async {
    final api = _Api([for (var i = 0; i < 8; i++) _idea('i$i', 'Idea $i')]);
    await _pump(tester, api);
    await tester.tap(find.widgetWithText(BlockChoice, 'Converted'));
    await tester.enterText(find.byType(TextField).last, 'nothing like it');
    await tester.pumpAndSettle();
    expect(find.text('No idea matches.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Student discount');
    await tester.tap(find.text('Capture'));
    await tester.pumpAndSettle();
    expect(_card('student discount'), findsOneWidget);
    expect(find.text('nothing like it'), findsNothing);
  });

  testWidgets('a long wall is searched, and hides converted ideas', (
    tester,
  ) async {
    await _pump(
      tester,
      _Api([
        for (var i = 0; i < 8; i++) _idea('i$i', 'Idea number $i'),
        _idea('c1', 'Shipped thing', prdId: 'prd-1'),
      ]),
    );
    await tester.tap(find.widgetWithText(BlockChoice, 'Converted'));
    await tester.pumpAndSettle();
    expect(_card('shipped thing'), findsOneWidget);
    expect(_card('idea number'), findsNothing);

    await tester.tap(find.widgetWithText(BlockChoice, 'Open'));
    await tester.enterText(find.byType(TextField).last, 'NUMBER 3');
    await tester.pumpAndSettle();
    expect(_card('idea number 3'), findsWidgets);
    expect(_card('idea number 4'), findsNothing);
    expect(_card('shipped thing'), findsNothing);
  });
}
