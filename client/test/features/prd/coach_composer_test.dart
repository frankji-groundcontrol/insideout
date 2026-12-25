import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/prd/coach_composer.dart';

const _desktop = TargetPlatformVariant({
  TargetPlatform.macOS,
  TargetPlatform.windows,
  TargetPlatform.linux,
});
const _touch = TargetPlatformVariant({
  TargetPlatform.android,
  TargetPlatform.iOS,
});

void main() {
  late TextEditingController box;
  late int sends;

  Future<void> pump(WidgetTester tester, {bool canSend = true}) async {
    box = TextEditingController();
    addTearDown(box.dispose);
    sends = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoachComposer(
            controller: box,
            hint: 'hint',
            sendTooltip: 'Send',
            onSend: canSend
                ? () {
                    sends++;
                    box.clear();
                  }
                : null,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  TextField field(WidgetTester tester) => tester.widget(find.byType(TextField));

  Future<void> enter(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(field(tester).textInputAction!);
    await tester.pump();
  }

  testWidgets('Enter sends and the focus stays', (tester) async {
    await pump(tester);
    expect(field(tester).focusNode!.hasFocus, isTrue, reason: 'autofocus');
    await tester.enterText(find.byType(TextField), 'Hello');
    await enter(tester);
    expect(sends, 1);
    expect(field(tester).focusNode!.hasFocus, isTrue);
  }, variant: _desktop);

  testWidgets('Enter keeps the text while sending is blocked', (tester) async {
    await pump(tester, canSend: false);
    await tester.enterText(find.byType(TextField), 'Hello');
    await enter(tester);
    expect(box.text, 'Hello');
    expect(field(tester).focusNode!.hasFocus, isTrue);
  }, variant: _desktop);

  testWidgets('Shift+Enter adds a line at the cursor', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), 'onetwo');
    box.selection = const TextSelection.collapsed(offset: 3);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await enter(tester);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(sends, 0);
    expect(box.text, 'one\ntwo');
    expect(box.selection, const TextSelection.collapsed(offset: 4));
  }, variant: _desktop);

  testWidgets('on a phone Enter adds a line and nothing takes the focus', (
    tester,
  ) async {
    await pump(tester);
    expect(field(tester).focusNode!.hasFocus, isFalse);
    await tester.showKeyboard(find.byType(TextField));
    expect(
      tester.testTextInput.setClientArgs!['inputAction'],
      'TextInputAction.newline',
    );
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    expect(sends, 0);
  }, variant: _touch);
}
