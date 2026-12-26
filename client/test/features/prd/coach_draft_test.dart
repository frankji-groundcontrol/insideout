import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/prd/coach_draft.dart';

import 'coach_agent_harness.dart';

// Typed text survives a reload, and stays with the person who typed it.
void main() {
  testWidgets('box text and an unstored message return after a remount', (
    tester,
  ) async {
    await AgentPage().open(tester, user: 'ann');
    await typeAndSend(tester, 'Lost on the way');
    await tester.enterText(find.byType(TextField), 'typed since');
    await leave(tester);

    await AgentPage().open(tester, user: 'bob');
    expect(composer(tester).text, isEmpty, reason: 'another account');
    await leave(tester);

    await AgentPage().open(tester, user: 'ann');
    expect(composer(tester).text, 'Lost on the way\n\ntyped since');
    const unsent = 'This message was not sent. Press Send to try again.';
    expect(find.text(unsent), findsOneWidget);
    await leave(tester);

    // Still there, and not joined twice.
    await AgentPage().open(tester, user: 'ann');
    expect(composer(tester).text, 'Lost on the way\n\ntyped since');
  });

  testWidgets('a message the transcript has does not return', (tester) async {
    await AgentPage().open(tester, user: 'cleo');
    await typeAndSend(tester, 'Stored');
    await leave(tester);
    final page = AgentPage(
      shown: [chat('user', 'Stored'), chat('assistant', 'Half a rep')],
    );
    await page.open(tester, user: 'cleo');
    expect(composer(tester).text, isEmpty);
  });

  testWidgets('a finished turn leaves nothing to return', (tester) async {
    final page = AgentPage();
    await page.open(tester, user: 'dan');
    await typeAndSend(tester, 'Answered');
    await page.say(tester, [
      {'type': 'message', 'text': 'Yes.'},
      {'type': 'done'},
    ]);
    await leave(tester);
    await AgentPage().open(tester, user: 'dan');
    expect(composer(tester).text, isEmpty);
  });

  test('nobody signed in: nothing is kept', () {
    CoachDraft open() =>
        CoachDraft(userId: null, about: 'p1', messages: const []);
    open().box.text = 'secret';
    expect(open().box.text, isEmpty);
  });
}
