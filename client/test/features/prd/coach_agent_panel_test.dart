import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/prd/coach_column.dart';
import 'package:insideout/features/prd/coach_message.dart';

import 'coach_agent_harness.dart';

void main() {
  testWidgets('loads, answers, shows what it read and drafts', (tester) async {
    final page = AgentPage();
    await page.open(tester, ready: false);
    expect(find.text('Loading coach…'), findsOneWidget);
    final w = page.worker;
    expect(w.sent.single, containsPair('apiBase', 'http://127.0.0.1:9/api/v1'));
    expect(w.sent.single, containsPair('locale', 'en-US'));

    w.say({'type': 'token'});
    await tester.pumpAndSettle();
    expect(w.sent.last, containsPair('token', 'short'));

    w.say({'type': 'ready'});
    await tester.pumpAndSettle();
    await typeAndSend(tester, 'Did we try this?');
    expect(w.sent.last, {'type': 'prompt', 'text': 'Did we try this?'});
    expect(find.text('Stop'), findsOneWidget);

    w.say({'type': 'source', 'id': 'p2', 'title': 'Old plan'});
    w.say({'type': 'source', 'id': 'p2', 'title': 'Old plan'});
    w.say({'type': 'delta', 'text': 'Yes, in'});
    await tester.pumpAndSettle();
    expect(find.text('Read: Old plan'), findsOneWidget);
    expect(find.text('Yes, in'), findsOneWidget);

    w.say({'type': 'drafted', 'section': 'goals'});
    w.say({'type': 'drafted', 'section': 'goals'});
    await tester.pumpAndSettle();
    expect(find.text('Changed: Goals & Success Metrics'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget, reason: 'it still works');
    w.say({'type': 'message', 'text': 'Yes, in spring.'});
    w.say({'type': 'done'});
    await tester.pumpAndSettle();
    expect(page.drafted, ['PRD', 'PRD']);
    expect(find.text('Changed: Goals & Success Metrics'), findsOneWidget);
    expect(find.text('Yes, in spring.'), findsOneWidget);
    expect(find.text('Read: Old plan'), findsOneWidget);
    expect(find.text('Stop'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(w.closed, isTrue, reason: 'left the PRD');
  });

  testWidgets('a refused message returns to the composer', (tester) async {
    final page = AgentPage();
    await page.open(tester, ready: false);
    final w = page.worker..say({'type': 'ready'});
    await tester.pumpAndSettle();
    await typeAndSend(tester, 'Hello');
    w.say({
      'type': 'failed',
      'error': 'slow down',
      'status': 429,
      'code': 'app_throttle',
      'retryAfterSeconds': 2,
      'undone': true,
      'reload': false,
    });
    await tester.pump();
    expect(composer(tester).text, 'Hello');
    expect(find.byType(CoachMessage), findsNothing);
    expect(find.text('Rate limited. Retry in 2s...'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(w.sent.last, {'type': 'prompt', 'text': 'Hello'});
  });

  const stale = {
    'type': 'failed',
    'error': 'moved on',
    'status': 409,
    'undone': true,
    'reload': true,
  };

  testWidgets('an out-of-date tab loads again and sends once by itself', (
    tester,
  ) async {
    final other = [chat('user', 'Elsewhere'), chat('assistant', 'Indeed')];
    final page = AgentPage(stored: other);
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    await page.say(tester, [stale]);
    expect(page.workers, hasLength(2));
    expect(page.workers.first.closed, isTrue);
    expect(composer(tester).text, isEmpty);
    expect(page.shown.map((m) => m.content), ['Elsewhere', 'Indeed', 'Hello']);
    expect(page.worker.prompts, isEmpty, reason: 'it is not ready yet');

    page.workers.first.say({'type': 'ready'}); // too late: it is closed
    expect(page.worker.prompts, isEmpty);
    await page.say(tester, [
      {'type': 'ready'},
    ]);
    expect(page.worker.prompts, ['Hello']);
    expect(find.byType(CoachNotice), findsNothing);
    expect(page.busy, [true]);

    await page.say(tester, [stale]);
    expect(page.workers, hasLength(3));
    expect(composer(tester).text, 'Hello');
    await page.say(tester, [
      {'type': 'ready'},
    ]);
    expect(page.worker.prompts, isEmpty, reason: 'once is enough');
    expect(page.shown, other);
    expect(page.busy, [true, false]);
    expect(sendAllowed(tester), isTrue);
  });

  testWidgets('a broken load can be retried', (tester) async {
    final page = AgentPage();
    await page.open(tester, ready: false);
    page.worker.breakDown();
    await tester.pumpAndSettle();
    expect(find.text('The coach could not be loaded.'), findsOneWidget);
    await tester.tap(find.text('Load again'));
    await tester.pumpAndSettle();
    expect(page.workers, hasLength(2));
    await page.say(tester, [
      {'type': 'ready'},
    ]);
    expect(find.text('The coach could not be loaded.'), findsNothing);
  });
}
