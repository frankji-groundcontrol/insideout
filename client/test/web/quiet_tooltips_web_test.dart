@TestOn('browser')
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/theme/quiet_tooltips.dart';

// Runs in Chrome: `flutter test --platform chrome test/web`.
void main() {
  for (final reader in [false, true]) {
    testWidgets(
      'screen reader $reader: bubble ${!reader}, name kept',
      (tester) async {
        final handle = reader ? tester.ensureSemantics() : null;
        await tester.pumpWidget(
          MaterialApp(
            builder: (_, child) => QuietTooltips(child: child!),
            home: const Tooltip(message: 'Tip', child: Text('box')),
          ),
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer();
        await mouse.moveTo(tester.getCenter(find.text('box')));
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Tip'), reader ? findsNothing : findsOneWidget);
        if (reader) {
          expect(tester.getSemantics(find.text('box')).tooltip, 'Tip');
        }
        await mouse.removePointer();
        await tester.pumpWidget(const SizedBox());
        handle?.dispose();
      },
      semanticsEnabled: false,
    );
  }
}
