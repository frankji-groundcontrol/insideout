import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/app.dart';
import 'package:insideout/chrome/app_nav_block.dart';
import 'package:insideout/chrome/utility_block.dart';
import 'package:insideout/widgets/pressable_block.dart';

import '_dock_test_helpers.dart';

void main() {
  for (final (width, dock) in const [(320.0, 40.0), (360.0, 44.0)]) {
    testWidgets('every button of the frame is thumb-sized at $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      addTearDown(tester.view.reset);
      await pumpDock(
        tester,
        focus: warmFocus(),
        roadmap: const AppScaffold(body: SizedBox()),
      );
      expect(tester.takeException(), isNull);

      for (final tip in ['Back', 'Dashboard', 'Alerts', 'Profile', 'More']) {
        final size = tester.getSize(find.byTooltip(tip));
        expect(size.shortestSide, greaterThanOrEqualTo(44), reason: tip);
      }
      for (final item in find.byType(PressableBlock).evaluate()) {
        final box = item.renderObject! as RenderBox;
        final rect = MatrixUtils.transformRect(
          box.getTransformTo(null),
          Offset.zero & box.size,
        );
        expect(rect.shortestSide, greaterThanOrEqualTo(dock));
      }
      expect(
        tester.getRect(find.byType(AppNavBlock)).right,
        lessThanOrEqualTo(tester.getRect(find.byType(UtilityBlock)).left),
      );
      expect(
        tester.getRect(find.byType(UtilityBlock)).height,
        AppScaffold.utilityHeight,
      );

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(find.text('Logout'), findsOneWidget);
      await tester.tap(find.text('Switch language'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('更多'), findsOneWidget);
    });
  }
}
