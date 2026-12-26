import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';

import '_prd_page_helpers.dart';

// An admin decides about the text they have read, and Save leaves the cursor
// out of the title.
void main() {
  late ChatsApi api;
  setUp(() {
    api = ChatsApi([])
      ..status = 'reviewing'
      ..sections = {for (final key in prdSectionKeys) key: 'old $key'};
  });

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await settle(tester);
  }

  testWidgets('changed text is shown before it can be approved', (
    tester,
  ) async {
    await pumpPrdPage(tester, api, openCoach: false);
    api.write({'goals': 'ship card data'});
    await tap(tester, 'Approve');
    expect(api.status, 'reviewing');
    expect(find.textContaining('“Goals'), findsOneWidget);
    expect(find.textContaining('decide again'), findsOneWidget);
    expect(find.text('ship card data'), findsOneWidget);

    await tap(tester, 'Approve');
    expect(api.status, 'approved');
  });

  testWidgets('saving an own edit first does not let changed text through', (
    tester,
  ) async {
    await pumpPrdPage(tester, api, openCoach: false);
    await tester.enterText(find.byType(TextField).first, 'New title');
    await settle(tester);
    api.write({'goals': 'ship card data'});
    await tap(tester, 'Approve');
    expect(api.title, 'New title');
    expect(api.status, 'reviewing');
    expect(find.textContaining('decide again'), findsOneWidget);
  });

  testWidgets('after Save the cursor is not in the title', (tester) async {
    await pumpPrdPage(tester, api, openCoach: false);
    await tester.tap(find.byType(TextField).first);
    await settle(tester);
    await tester.tap(find.text('old background'));
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'old background'),
      'mine',
    );
    await settle(tester);
    // As a browser with a screen reader does, and as Tab does.
    Focus.of(tester.element(find.text('Save'))).requestFocus();
    await settle(tester);
    await tap(tester, 'Save');
    expect(find.text('Saved'), findsOneWidget);
    for (final box in tester.widgetList<EditableText>(
      find.byType(EditableText),
    )) {
      expect(box.focusNode.hasFocus, isFalse);
    }
  });
}
