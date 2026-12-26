import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/router.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

import 'features/auth/_auth_test_helpers.dart';

void main() {
  testWidgets('landing offers register when signed out', (tester) async {
    final session = Session();
    session.ready = true;
    session.api = QuietAuthApi();
    await tester.binding.setSurfaceSize(const Size(1200, 5000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          ),
        ],
        child: MaterialApp.router(routerConfig: buildRouter(session)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start shaping'), findsNWidgets(2));
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Capture the spark'), findsOneWidget);
    expect(find.text('Ready to walk the loop?'), findsOneWidget);

    await tester.tap(find.widgetWithText(BlockButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('InsideOut'), findsWidgets);
  });
}
