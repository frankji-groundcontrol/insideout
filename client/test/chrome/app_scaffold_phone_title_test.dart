import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/app.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'AppScaffold places paintTitle across full phone width below the top bar',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      final session = Session()
        ..ready = true
        ..user = UserProfile(
          id: 'u1',
          email: 'author@example.test',
          username: 'A',
          bio: '',
          keywords: const [],
        );
      final router = GoRouter(
        initialLocation: '/workspace/ws1',
        routes: [
          GoRoute(
            path: '/workspace/:id',
            builder: (_, _) => const AppScaffold(
              title: 'InsideOut Demo Team',
              paintTitle: true,
              body: SizedBox.shrink(),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider(create: (_) => LoopFocus()),
            ChangeNotifierProvider(
              create: (_) =>
                  Appearance(store: MemorySettingsStore(), locale: 'en-US'),
            ),
          ],
          child: MaterialApp.router(
            theme: cobaltTheme(Cobalt.dark, brightness: Brightness.dark),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleRect = tester.getRect(find.text('InsideOut Demo Team'));
      expect(titleRect.top, greaterThanOrEqualTo(AppScaffold.utilityHeight));
      expect(titleRect.left, lessThanOrEqualTo(Cobalt.space6 + 1));
      // Full-width row (Ahem test font wraps to 2 lines at ~62px vs 7 lines / ~86px wide before).
      expect(titleRect.width, greaterThan(250));
      expect(titleRect.height, lessThan(100));
    },
  );
}
