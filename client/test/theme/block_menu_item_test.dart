import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/theme/block_menu_item.dart';

import '_block_test_helpers.dart';

void main() {
  testWidgets('a menu opens on its first row and the arrows walk it', (
    tester,
  ) async {
    String? picked;
    await tester.pumpWidget(
      host(
        PopupMenuButton<String>(
          onSelected: (v) => picked = v,
          itemBuilder: (_) => const [
            BlockMenuItem(value: 'a', child: Text('First')),
            BlockMenuItem(value: 'b', child: Text('Second')),
            BlockMenuItem(value: 'c', child: Text('Third')),
          ],
        ),
      ),
    );
    final button = find.byType(PopupMenuButton<String>);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked, 'b');

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('First'), findsNothing);
  });
}
