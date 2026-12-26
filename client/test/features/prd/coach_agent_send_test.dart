import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/prd/coach_column.dart';

import 'coach_agent_harness.dart';

const _done = {'type': 'done'};
Map<String, dynamic> _delta(String text) => {'type': 'delta', 'text': text};
Map<String, dynamic> _reply(String text) => {'type': 'message', 'text': text};
Map<String, dynamic> _refused({String? code}) => {
  'type': 'failed',
  'error': 'no',
  'status': code == null ? 500 : null,
  'code': code,
  'undone': true,
  'reload': false,
};

// What happens to a message from the tap on Send to the end of its turn.
void main() {
  testWidgets('typing goes on while it loads and answers; Send is blocked', (
    tester,
  ) async {
    final page = AgentPage();
    await page.open(tester, ready: false);
    await tester.enterText(find.byType(TextField), 'early');
    expect(composer(tester).text, 'early');
    expect(find.text('Loading coach…'), findsOneWidget);
    expect(sendAllowed(tester), isFalse);

    await page.say(tester, [
      {'type': 'ready'},
    ]);
    await typeAndSend(tester, 'early');
    await tester.enterText(find.byType(TextField), 'next');
    expect(composer(tester).text, 'next');
    expect(sendAllowed(tester), isFalse);

    await page.say(tester, [_refused()]);
    expect(composer(tester).text, 'early\n\nnext');
  });

  testWidgets('the page refuses: nothing is sent and the text stays', (
    tester,
  ) async {
    final page = AgentPage(beforeSend: () async => false);
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    expect(page.worker.prompts, isEmpty);
    expect(page.shown, isEmpty);
    expect(composer(tester).text, 'Hello');
    expect(page.busy, [true, false]);
    expect(sendAllowed(tester), isTrue);
  });

  testWidgets('two quick taps send once, and Stop waits for the send', (
    tester,
  ) async {
    final saved = Completer<bool>();
    final page = AgentPage(beforeSend: () => saved.future);
    await page.open(tester);
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.tap(find.byTooltip('Send'));
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Stop'), findsNothing);
    saved.complete(true);
    await tester.pumpAndSettle();
    expect(page.worker.prompts, ['Hello']);
    await tester.tap(find.text('Stop'));
    expect(page.worker.sent.last, {'type': 'stop'});
  });

  testWidgets('leaving while the page saves is quiet', (tester) async {
    final saved = Completer<bool>();
    final page = AgentPage(beforeSend: () => saved.future);
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    await leave(tester);
    saved.complete(true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(page.worker.prompts, isEmpty);
  });

  testWidgets('a crash while the page saves gives the text back once', (
    tester,
  ) async {
    final saved = Completer<bool>();
    final page = AgentPage(beforeSend: () => saved.future);
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    page.worker.breakDown();
    await tester.pumpAndSettle();
    saved.complete(true);
    await tester.pumpAndSettle();
    expect(page.worker.prompts, isEmpty);
    expect(composer(tester).text, 'Hello');
    expect(page.busy, [true, false]);
  });

  testWidgets('a stop before anything started shows no error', (tester) async {
    final page = AgentPage();
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    await page.say(tester, [_refused(code: 'stopped')]);
    expect(composer(tester).text, 'Hello');
    expect(find.byType(CoachNotice), findsNothing);
    expect(page.busy, [true, false]);
  });

  testWidgets('a finished turn reports idle and is read out', (tester) async {
    final page = AgentPage();
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    expect(page.busy, [true]);
    await page.say(tester, [_delta('Hi'), _reply('Hi'), _done]);
    expect(page.busy, [true, false]);
    expect(tester.takeAnnouncements().map((a) => a.message), [
      'The coach replied',
    ]);
  });

  testWidgets('a crash before anything was stored gives the text back', (
    tester,
  ) async {
    final page = AgentPage(stored: const []);
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    await page.say(tester, [_delta('Half a rep')]);
    page.worker.breakDown();
    await tester.pumpAndSettle();
    expect(composer(tester).text, 'Hello');
    expect(page.shown, isEmpty);
    expect(page.busy, [true, false]);

    // The next reply starts empty.
    await tester.tap(find.text('Load again'));
    await page.say(tester, [
      {'type': 'ready'},
    ]);
    await tester.tap(find.byTooltip('Send'));
    await page.say(tester, [_delta('Whole')]);
    expect(find.text('Whole'), findsOneWidget);
    expect(find.textContaining('Half a rep'), findsNothing);
  });

  testWidgets('a crash after the message was stored does not double it', (
    tester,
  ) async {
    final page = AgentPage(
      stored: [chat('user', 'Hello'), chat('assistant', 'First step')],
    );
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    page.worker.breakDown();
    await tester.pumpAndSettle();
    expect(composer(tester).text, isEmpty);
    expect(find.text('Hello'), findsOneWidget);
    expect(page.busy, [true, false]);
  });

  testWidgets('a stopped or lost answer can be asked for again', (
    tester,
  ) async {
    final page = AgentPage(
      shown: [chat('user', 'Hi'), chat('assistant', 'Yo')],
    );
    await page.open(tester);
    expect(find.text('Send again'), findsNothing);
    await typeAndSend(tester, 'Hello');
    expect(find.text('Send again'), findsNothing, reason: 'under way');
    await page.say(tester, [
      {'type': 'done', 'stopped': true},
    ]);
    expect(
      find.text('Stopped. Your last message has no full answer.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Send again'));
    await tester.pumpAndSettle();
    expect(page.worker.prompts, ['Hello', 'Hello']);

    // Half of it came: a stall says so, too.
    await page.say(tester, [
      _reply('I will look.'),
      {'type': 'failed', 'error': 'x', 'code': 'upstream_stall'},
    ]);
    expect(
      find.text('The coach stopped responding. Try again.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Send again'));
    await page.say(tester, [_reply('Here.'), _done]);
    expect(page.worker.prompts, hasLength(3));
    expect(find.text('Send again'), findsNothing);
  });

  testWidgets('a question without an answer offers it after a reload', (
    tester,
  ) async {
    final page = AgentPage(
      shown: [chat('user', 'Hi'), chat('assistant', 'Yo'), chat('user', '')],
    );
    await page.open(tester);
    expect(find.text('Your last message has no full answer.'), findsOneWidget);
    await tester.tap(find.text('Send again'));
    await tester.pumpAndSettle();
    expect(page.worker.prompts, ['Please answer my last message.']);
  });
}
