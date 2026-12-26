import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';

import 'package:insideout/coach_agent/draft_store_stub.dart';

import '_prd_page_helpers.dart';

// Which chat is open, and what may change it. The page's own wiring runs; the
// tests speak for the coach panel and hold back the server's answers.
void main() {
  late ChatsApi api;
  setUp(() => api = ChatsApi([chat('a', 'Alpha'), chat('b', 'Beta')]));

  String? open(WidgetTester tester) => coach(tester).conversation?.id;

  Future<void> openBeta(WidgetTester tester) async {
    await tapTip(tester, 'Chats');
    await tester.tap(find.text('Beta'));
    await settle(tester);
  }

  testWidgets('a late refresh or stage answer leaves another chat alone', (
    tester,
  ) async {
    api.chats.first = chat('a', 'Alpha', pendingStage: 'draft');
    await pumpPrdPage(tester, api);
    api.gates['get a'] = Completer();
    api.gates['confirm a'] = Completer();
    unawaited(coach(tester).onTurnDone!());
    unawaited(coach(tester).onConfirmStage!());
    await openBeta(tester);
    expect(open(tester), 'b');

    api.gates['get a']!.complete();
    api.gates['confirm a']!.complete();
    await settle(tester);
    expect(open(tester), 'b');
    expect(coach(tester).conversation!.stage, 'clarify');
    expect(coach(tester).messages.single.content, 'asked in b');
  });

  testWidgets('a refresh does not wipe a message sent meanwhile', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    api.gates['get a'] = Completer();
    unawaited(coach(tester).onTurnDone!());
    coach(tester).onMessage!(ChatMessage(id: '', role: 'user', content: 'new'));
    api.gates['get a']!.complete();
    await settle(tester);
    expect(coach(tester).messages.last.content, 'new');
  });

  testWidgets('New chat opens an empty one, which offers no further New', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    expect(find.text('Alpha'), findsOneWidget);
    await tapTip(tester, 'New chat');
    expect(open(tester), 'new');
    expect(coach(tester).messages, isEmpty);
    expect(find.text('New chat'), findsOneWidget, reason: 'the title');
    expect(find.byTooltip('New chat'), findsNothing);
    expect(find.byTooltip('Chats'), findsOneWidget);
  });

  testWidgets('a chat that fails to open leaves the current one', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    api.fails['messages b'] = ApiException('down', status: 500);
    await openBeta(tester);
    expect(open(tester), 'a');
    expect(coach(tester).messages.single.content, 'asked in a');
    expect(find.text('Server hiccup — try again'), findsOneWidget);
  });

  testWidgets('a message sent while another chat loads keeps its chat', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    api.gates['new'] = Completer();
    await tapTip(tester, 'New chat');
    coach(tester).onBusy!(true);
    api.gates['new']!.complete();
    await settle(tester);
    expect(open(tester), 'a');
  });

  testWidgets('a chat deleted elsewhere gives way to the current one', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    coach(tester).onBusy!(true);
    api.chats = [api.chats.last];
    await coach(tester).onTurnDone!();
    await settle(tester);
    expect(open(tester), 'b');
    expect(find.text('That chat was deleted.'), findsOneWidget);
    // The panel that was busy went with its chat.
    expect(find.byTooltip('New chat'), findsOneWidget);
    await tapTip(tester, 'New chat');
    expect(open(tester), 'new');

    api.chats = [];
    await coach(tester).onTurnDone!();
    await settle(tester);
    expect(find.text('Start coaching'), findsOneWidget);
    expect(find.byTooltip('Chats'), findsNothing);
  });

  testWidgets('someone who may not coach sees no New chat', (tester) async {
    api.access = 'view';
    await pumpPrdPage(tester, api);
    expect(find.byTooltip('Chats'), findsOneWidget);
    expect(find.byTooltip('New chat'), findsNothing);
  });

  testWidgets(
    'undo shows the PRD again, and a refused one reads the chat again',
    (tester) async {
      api.sections = {'background': 'by the coach'};
      await pumpPrdPage(tester, api);
      await coach(tester).onUndoWrite!('w1');
      await settle(tester);
      expect(find.text('before the coach'), findsOneWidget);
      expect(api.calls, containsAllInOrder(['undo', 'get a', 'messages a']));

      api.fails['undo'] = ApiException(
        'x',
        status: 409,
        code: 'section_changed',
      );
      api.calls.clear();
      // The transcript shows the reason (coach_agent_reading_test.dart).
      await expectLater(
        coach(tester).onUndoWrite!('w1'),
        throwsA(isA<ApiException>()),
      );
      expect(api.calls, containsAllInOrder(['undo', 'get a']));
    },
  );

  testWidgets('the coach is open beside an idea only where it covers nothing', (
    tester,
  ) async {
    const wide = Size(2048, 900);
    final open = find.byTooltip('Close the coach');
    final waits = find.byTooltip('Open the coach: something waits for you');
    await pumpPrdPage(tester, api, openCoach: false, size: wide);
    expect(open, findsOneWidget);
    expect(
      tester.getRect(find.byKey(const Key('coach-window'))).left,
      greaterThanOrEqualTo(
        tester.getRect(find.byType(SingleChildScrollView).first).right,
      ),
    );
    for (final size in const [Size(1440, 900), Size(600, 900)]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpPrdPage(tester, api, openCoach: false, size: size);
      expect(open, findsNothing, reason: 'it would cover the PRD');
      expect(waits, findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    api.empty.add('a'); // the idea was a title only
    await pumpPrdPage(tester, api, openCoach: false, size: wide);
    expect(open, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    api.sections = {'background': 'Written'};
    await pumpPrdPage(tester, api, openCoach: false, size: wide);
    expect(open, findsNothing);
    expect(waits, findsNothing);
  });

  testWidgets('a message that a reload held up marks the bubble', (
    tester,
  ) async {
    api.sections = {'background': 'Written'};
    writeDraft('coach.u-me.prd-1.sending', 'on its way');
    addTearDown(() => writeDraft('coach.u-me.prd-1.sending', null));
    await pumpPrdPage(tester, api, openCoach: false);
    expect(
      find.byTooltip('Open the coach: something waits for you'),
      findsOneWidget,
    );
  });
}
