import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/app_nav_block.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/prd/unsaved_edits.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

bool _dirty() => true;

void main() {
  testWidgets(
    'AppNavBlock Back on dirty /prd/:id triggers GoRoute.onExit only once',
    (tester) async {
      watchEdits(_dirty);
      addTearDown(() => unwatchEdits(_dirty));

      final router = GoRouter(
        initialLocation: '/prd/p1',
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (_, _) => const Scaffold(body: Text('Dash')),
          ),
          GoRoute(
            path: '/prd/:id',
            onExit: (c, _) => mayLeaveEdits(c),
            builder: (_, _) => const Scaffold(
              body: Stack(children: [Text('PRD'), AppNavBlock()]),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(
              create: (_) => Session()
                ..ready = true
                ..user = UserProfile(
                  id: 'u1',
                  email: 'a@b.c',
                  username: 'A',
                  bio: '',
                  keywords: const [],
                ),
            ),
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

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      expect(find.text('Leave without saving?'), findsOneWidget);

      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      // Must land directly on /dashboard without a second dialog.
      expect(find.text('Leave without saving?'), findsNothing);
      expect(find.text('Dash'), findsOneWidget);
    },
  );
}
