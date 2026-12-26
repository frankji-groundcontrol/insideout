import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/theme/block_selectable.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:insideout/widgets/diagram/diagram_view.dart';

Future<void> _show(WidgetTester tester, String source, {double width = 380}) =>
    tester.pumpWidget(
      MaterialApp(
        theme: cobaltTheme(Cobalt.dark, brightness: Brightness.dark),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: SingleChildScrollView(child: DiagramView(source: source)),
            ),
          ),
        ),
      ),
    );

const _wide = 'graph LR\nA[老师] --> B[Second] --> C[Third] --> D[Fourth]';

Size _drawn(WidgetTester tester) => tester
    .getRect(
      find.descendant(
        of: find.byType(FittedBox),
        matching: find.byType(CustomPaint),
      ),
    )
    .size;

void main() {
  testWidgets('shrinks to the width there is, and never grows', (tester) async {
    await _show(tester, _wide, width: 200);
    expect(
      _drawn(tester).width,
      moreOrLessEquals(200 - 2 * (Cobalt.space3 + 1)),
    );
    await _show(tester, 'graph LR\nA', width: 700);
    expect(_drawn(tester).width, lessThan(100));
  });

  testWidgets('a tap opens it full screen; the button and Escape close it', (
    tester,
  ) async {
    await _show(tester, _wide);
    for (final close in [
      () => tester.tap(find.byIcon(Icons.close)),
      () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
    ]) {
      await tester.tap(find.byType(DiagramView));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await close();
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
    }
  });

  testWidgets('a screen reader hears what is in it', (tester) async {
    await _show(tester, _wide);
    expect(
      tester.getSemantics(find.byType(FittedBox)),
      isSemantics(
        label:
            '老师; Second; Third; Fourth; 老师 → Second; '
            'Second → Third; Third → Fourth',
        isButton: true,
        isImage: true,
        hasTapAction: true,
      ),
    );
  });

  testWidgets('what cannot be drawn shows as its text', (tester) async {
    await _show(tester, 'gitGraph\n  commit');
    expect(find.text('gitGraph\n  commit'), findsOneWidget);
    // And is drawn once it can be.
    await _show(tester, _wide);
    expect(find.byType(BlockSelectable), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
