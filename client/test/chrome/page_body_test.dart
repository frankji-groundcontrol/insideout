import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/app.dart';
import 'package:insideout/chrome/product_dock.dart';
import 'package:insideout/features/prd/coach_bubble.dart';
import 'package:insideout/features/prd/coach_window.dart';
import 'package:insideout/theme/block_button.dart';

import '_dock_test_helpers.dart';

void main() {
  late ScrollController scroll;

  Future<void> pump(WidgetTester tester, {bool coach = false}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 700);
    addTearDown(tester.view.reset);
    scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pumpDock(
      tester,
      focus: warmFocus(),
      roadmap: AppScaffold(
        body: Stack(
          children: [
            Center(
              child: SizedBox(
                width: 600,
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.only(bottom: ProductDock.clearance),
                  children: [
                    for (var i = 0; i < 12; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: BlockButton(label: 'Row $i', onPressed: () {}),
                      ),
                  ],
                ),
              ),
            ),
            if (coach) const CoachWindow(replies: 0, child: SizedBox()),
          ],
        ),
      ),
    );
  }

  testWidgets('the wheel rolls the page from its side margins, once', (
    tester,
  ) async {
    await pump(tester);
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    for (final x in const [100.0, 720.0]) {
      scroll.jumpTo(0);
      await tester.sendEventToBinding(mouse.hover(Offset(x, 300)));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 120)));
      await tester.pump();
      expect(scroll.offset, 120, reason: 'pointer at $x');
    }
  });

  testWidgets('Tab walks the whole page before the dock, never under it', (
    tester,
  ) async {
    await pump(tester);
    final covered = 700 - ProductDock.clearance;
    var rows = 0;
    var inDock = false;
    for (var i = 0; i < 40 && !inDock; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final node = FocusManager.instance.primaryFocus!;
      if (node.context!.findAncestorWidgetOfExactType<ProductDock>() != null) {
        inDock = true;
      } else if (node.context!.findAncestorWidgetOfExactType<ListView>() !=
          null) {
        rows++;
        expect(node.rect.bottom, lessThanOrEqualTo(covered + 1));
      }
    }
    expect(inDock, isTrue);
    expect(rows, 12);
  });

  testWidgets('the coach button is above the fade and last on the page', (
    tester,
  ) async {
    await pump(tester, coach: true);
    final fade = tester.getRect(
      find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).gradient != null,
      ),
    );
    final bubble = find.byIcon(Icons.chat_bubble);
    expect(tester.getRect(bubble).bottom, lessThanOrEqualTo(fade.top));

    var rows = 0;
    for (var i = 0; i < 60; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final at = FocusManager.instance.primaryFocus!.context!;
      if (at.findAncestorWidgetOfExactType<CoachBubble>() != null) break;
      if (at.findAncestorWidgetOfExactType<ListView>() != null) rows++;
    }
    expect(rows, 12, reason: 'every row comes before the coach');
  });
}
