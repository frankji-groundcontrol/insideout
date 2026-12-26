import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/auth/auth_door.dart';
import 'package:insideout/features/auth/auth_form.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/session/token_store.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

// Run with --dart-define=LIVE_AUTH_TEST=true against the local invitation-only
// service. Only reads the public configuration, never submits credentials.
class _LiveAuthBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  const live = bool.fromEnvironment('LIVE_AUTH_TEST');
  if (live) _LiveAuthBinding();
  testWidgets(
    'switching Login to Register fetches authConfig and shows invitation code',
    (tester) async {
      final session = Session(store: MemoryTokenStore())..ready = true;
      expect(await session.api.authConfig(), 'invitation_only');
      final prompt = ValueNotifier(AuthPrompt.login);
      addTearDown(prompt.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider(
              create: (_) =>
                  Appearance(store: MemorySettingsStore(), locale: 'en-US'),
            ),
          ],
          child: MaterialApp(
            theme: cobaltTheme(Cobalt.dark, brightness: Brightness.dark),
            home: Scaffold(
              body: ValueListenableBuilder<AuthPrompt>(
                valueListenable: prompt,
                builder: (_, current, _) => SingleChildScrollView(
                  child: AuthForm(
                    prompt: current,
                    onSwitch: () => prompt.value = current == AuthPrompt.login
                        ? AuthPrompt.register
                        : AuthPrompt.login,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Invitation code'), findsNothing);

      await tester.tap(find.text("Don't have an account?"));
      await tester.pumpAndSettle();

      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (find.text('Invitation code').evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Invitation code'), findsOneWidget);
    },
    skip: !live,
  );
}
