import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/app.dart';
import 'package:insideout/chrome/product_dock.dart';
import 'package:insideout/theme/block_button.dart';

import '_dock_test_helpers.dart';

void main() {
  late ScrollController scroll;

  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 700);
    addTearDown(tester.view.reset);
    scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pumpDock(
      tester,
      focus: warmFocus(),
      roadmap: AppScaffold(
        body: Center(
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
}
