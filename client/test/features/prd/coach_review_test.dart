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
      {'type': 'review'},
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
    expect(page.api.answers, ['f1 kept', 'f2 fixing']);
    expect(
      page.worker.prompts.single,
      allOf(contains('Too vague.'), contains('Count the open shifts.')),
    );
    expect(find.text('Fix it'), findsNothing);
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
