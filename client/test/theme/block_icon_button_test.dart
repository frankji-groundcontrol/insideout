import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/theme/block_icon_button.dart';

import '_block_test_helpers.dart';

void main() {
  for (final name in [null, 'Close', 'Close the dialog']) {
    testWidgets('one accessible name with semantic label $name', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          Center(
            child: BlockIconButton(
              icon: Icons.close,
              tooltip: 'Close',
              semanticLabel: name,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(find.byTooltip('Close'), findsOneWidget);
      final node = tester.getSemantics(find.byIcon(Icons.close));
      expect(node.label, name ?? 'Close');
      expect(node.tooltip, isEmpty);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    });
  }
}
