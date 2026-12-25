import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/prd/coach_history.dart';

import '_prd_page_helpers.dart';

void main() {
  testWidgets('typing in the search box narrows the list, clearing restores', (
    tester,
  ) async {
    final api = ChatsApi([chat('a', 'Alpha'), chat('b', 'Beta')]);
    await pumpPrdPage(tester, api);
    await tapTip(tester, 'Chats');
    Finder inList(Finder f) =>
        find.descendant(of: find.byType(CoachHistory), matching: f);
    final box = inList(find.byType(TextField));
    expect(find.text('Search your chats'), findsOneWidget);

    await tester.enterText(box, 'be');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(box, 'bet ');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(inList(find.text('Beta')), findsOneWidget);
    expect(inList(find.text('Alpha')), findsNothing);
    expect(
      api.calls.where((c) => c.startsWith('list ')),
      ['list bet'],
      reason: 'one request once the typing pauses',
    );

    await tester.enterText(box, 'nothing');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settle(tester);
    expect(find.text('No chat holds all of these words.'), findsOneWidget);

    await tapTip(tester, 'Clear the search');
    expect(inList(find.text('Alpha')), findsOneWidget);
    expect(inList(find.text('Beta')), findsOneWidget);
  });
}
