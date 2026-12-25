import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';

import 'coach_agent_harness.dart';

ReviewFinding finding(String id, String issue) => ReviewFinding(
  id: id,
  section: 'goals',
  severity: 'major',
  issue: issue,
  suggestion: 'Count the open shifts.',
);

void main() {
  testWidgets('findings come one at a time; the person keeps or mends each', (
    tester,
  ) async {
    final page = AgentPage(shown: [chat('assistant', 'Written.')]);
    await page.open(tester);
    expect(find.text('Fix it'), findsNothing);

    page.api.findings = [
      finding('f1', 'No measure.'),
      finding('f2', 'Too vague.'),
    ];
    await page.say(tester, [
      {'type': 'review', 'state': 'done'},
    ]);
    expect(find.textContaining('No measure.'), findsNothing);
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No measure.'), findsOneWidget);
    expect(find.textContaining('look at: 2'), findsOneWidget);
    expect(find.textContaining('Too vague.'), findsNothing);

    await tester.tap(find.text('Keep as is'));
    await tester.pumpAndSettle();
    expect(page.api.answers, ['f1 kept']);
    expect(page.worker.prompts, isEmpty);

    await tester.tap(find.text('Fix it'));
    await tester.pumpAndSettle();
    expect(page.worker.prompts.single, contains('Goals'));
    expect(page.api.answers, ['f1 kept'], reason: 'nothing is mended yet');
    await page.say(tester, [
      {'type': 'message', 'text': 'Mended.'},
      {'type': 'done'},
    ]);
    expect(page.api.answers, ['f1 kept', 'f2 fixing']);
    expect(find.text('Show'), findsNothing);
    await leave(tester);
  });

  testWidgets('a point stays when its message was refused or stopped', (
    tester,
  ) async {
    final page = AgentPage(shown: [chat('assistant', 'Written.')]);
    page.api.findings = [finding('f1', 'No measure.')];
    await page.open(tester);
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    for (final end in [
      [
        {'type': 'failed', 'error': 'x', 'status': 409, 'undone': true},
      ],
      [
        {'type': 'message', 'text': 'Half'},
        {'type': 'done'},
      ],
    ]) {
      await tester.tap(find.text('Fix it'));
      await tester.pumpAndSettle();
      if (end.length > 1) await tester.tap(find.text('Stop'));
      await page.say(tester, end);
      expect(page.api.answers, isEmpty);
      expect(find.text('Fix it'), findsOneWidget);
    }
    // A later message mends nothing either.
    await typeAndSend(tester, 'Hello');
    await page.say(tester, [
      {'type': 'message', 'text': 'Hi.'},
      {'type': 'done'},
    ]);
    expect(page.api.answers, isEmpty);
    await leave(tester);
  });

  testWidgets('a reading says that it runs and how it ended', (tester) async {
    final heard = <int>[];
    final page = AgentPage(shown: [chat('assistant', 'Written.')])
      ..onFindings = heard.add;
    await page.open(tester);
    for (final (state, text) in [
      ('started', 'Having the PRD read with fresh eyes'),
      (
        'done',
        'I read your PRD again from start to end and found nothing to mend.',
      ),
      (
        'failed',
        'I could not read your PRD again just now. Ask me to review it.',
      ),
    ]) {
      await page.say(tester, [
        {'type': 'review', 'state': state},
      ]);
      expect(find.text(text), findsOneWidget);
      expect(sendAllowed(tester), isTrue);
    }
    page.api.findings = [finding('f1', 'No measure.')];
    await page.say(tester, [
      {'type': 'review', 'state': 'done'},
    ]);
    expect(find.text('Show'), findsOneWidget);
    expect(heard.last, 1);
    await leave(tester);
  });

  testWidgets('no finding can be answered while the coach works', (
    tester,
  ) async {
    final page = AgentPage(shown: [chat('assistant', 'Written.')]);
    page.api.findings = [finding('f1', 'No measure.')];
    await page.open(tester);
    expect(find.text('Show'), findsOneWidget);
    await typeAndSend(tester, 'Hello');
    expect(find.text('Show'), findsNothing);
    await leave(tester);
  });
}
