import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/coach_history.dart';

import '_prd_page_helpers.dart';

void main() {
  late ChatsApi api;
  setUp(() => api = ChatsApi([chat('a', 'Alpha'), chat('b', 'Beta')]));

  String? open(WidgetTester tester) => coach(tester).conversation?.id;
  Finder inList(Finder f) =>
      find.descendant(of: find.byType(CoachHistory), matching: f);

  Future<void> menu(WidgetTester tester, String title, String item) async {
    final row = find.ancestor(
      of: inList(find.text(title)),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: row.first, matching: find.byIcon(Icons.more_vert)),
    );
    await settle(tester);
    await tester.tap(find.text(item));
    await settle(tester);
  }

  testWidgets('the list marks the open chat, opens another and goes back', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    await tapTip(tester, 'Chats');
    expect(find.text('Open now · 2026-12-01'), findsOneWidget);
    expect(
      tester
          .getSize(
            find
                .ancestor(
                  of: inList(find.text('Beta')),
                  matching: find.byType(Row),
                )
                .first,
          )
          .height,
      greaterThanOrEqualTo(48),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byType(CoachHistory), findsNothing);
    expect(open(tester), 'a');

    await tapTip(tester, 'Chats');
    await tester.tap(inList(find.text('Beta')));
    await settle(tester);
    expect(find.byType(CoachHistory), findsNothing);
    expect(open(tester), 'b');
    expect(find.text('Beta'), findsOneWidget, reason: 'the title');
    expect(api.calls.where((c) => c == 'list'), hasLength(2));
  });

  testWidgets('renaming changes the list and the title', (tester) async {
    await pumpPrdPage(tester, api);
    await tapTip(tester, 'Chats');
    await menu(tester, 'Alpha', 'Rename chat');
    await tester.tap(find.text('Save').last);
    await settle(tester);
    expect(api.calls, isNot(contains('rename a')), reason: 'unchanged');

    await menu(tester, 'Alpha', 'Rename chat');
    await tester.enterText(find.byType(TextField).last, ' Launch ');
    await tester.tap(find.text('Save').last);
    await settle(tester);
    expect(inList(find.text('Launch')), findsOneWidget);
    await tapTip(tester, 'Back to the chat');
    expect(find.text('Launch'), findsOneWidget);
  });

  testWidgets('a name that was not saved stays in its dialog', (tester) async {
    await pumpPrdPage(tester, api);
    await tapTip(tester, 'Chats');
    api.fails['rename a'] = ApiException('down', status: 500);
    await menu(tester, 'Alpha', 'Rename chat');
    await tester.enterText(find.byType(TextField).last, 'Launch');
    await tester.tap(find.text('Save').last);
    await settle(tester);
    expect(find.text('Launch'), findsOneWidget);
    expect(find.text('Server hiccup — try again'), findsOneWidget);
    api.fails.clear();
    await tester.tap(find.text('Save').last);
    await settle(tester);
    expect(inList(find.text('Launch')), findsOneWidget);
  });

  testWidgets('deleting asks first, and the open chat gives way to the next', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    await tapTip(tester, 'Chats');
    await menu(tester, 'Alpha', 'Delete chat');
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(api.chats, hasLength(2));
    expect(open(tester), 'a');

    await menu(tester, 'Alpha', 'Delete chat');
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(inList(find.text('Alpha')), findsNothing);
    expect(find.text('Open now · 2026-12-01'), findsOneWidget);
    expect(open(tester), 'b');

    await menu(tester, 'Beta', 'Delete chat');
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.text('Start coaching'), findsOneWidget);
    expect(find.byType(CoachHistory), findsNothing);
  });

  testWidgets('while the coach answers, the open chat stays', (tester) async {
    await pumpPrdPage(tester, api);
    coach(tester).onBusy!(true);
    await settle(tester);
    await tapTip(tester, 'New chat');
    expect(api.calls, isNot(contains('new')));

    await tapTip(tester, 'Chats');
    expect(find.text('Wait for the reply or stop it first.'), findsOneWidget);
    await tester.tap(inList(find.text('Beta')));
    await settle(tester);
    expect(open(tester), 'a');
    await menu(tester, 'Alpha', 'Delete chat');
    expect(find.text('Cancel'), findsNothing, reason: 'the item is disabled');
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);

    // The reply arrives behind the list.
    coach(tester).onMessage!(
      ChatMessage(id: '', role: 'assistant', content: 'The answer'),
    );
    coach(tester).onBusy!(false);
    await settle(tester);
    expect(find.text('Wait for the reply or stop it first.'), findsNothing);
    await tapTip(tester, 'Back to the chat');
    expect(find.text('The answer'), findsOneWidget);
  });

  testWidgets('a list that fails offers a retry', (tester) async {
    await pumpPrdPage(tester, api);
    api.fails['list'] = ApiException('down', status: 500);
    await tapTip(tester, 'Chats');
    expect(find.text('Server hiccup — try again'), findsOneWidget);
    api.fails.clear();
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(inList(find.text('Beta')), findsOneWidget);
  });

  for (final width in [320.0, 390.0]) {
    for (final (locale, chats, back) in [
      ('en-US', 'Chats', 'Back to the chat'),
      ('zh-CN', '对话记录', '返回对话'),
    ]) {
      testWidgets('it fits $width px in $locale with a long title', (
        tester,
      ) async {
        api.chats = [
          chat('a', 'A very long title that no phone can show ' * 2),
          chat('b', '一段很长的对话标题' * 8),
        ];
        await pumpPrdPage(
          tester,
          api,
          size: Size(width, 800),
          locale: locale,
          openCoach: false,
        );
        tester.takeException(); // the desk itself is not under test here
        await tester.tap(find.byIcon(Icons.chat_bubble));
        await settle(tester);
        coach(tester).onBusy!(true);
        await tapTip(tester, chats);
        expect(find.byType(CoachHistory), findsOneWidget);
        await tester.enterText(inList(find.byType(TextField)), '对话');
        await settle(tester);
        expect(tester.takeException(), isNull);
        await tapTip(tester, back);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
