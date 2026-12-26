import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/auth/auth_door.dart';
import 'package:insideout/router.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/emailed_page.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/session/token_store.dart';
import 'package:insideout/theme/block_field.dart';
import 'package:provider/provider.dart';

import '_session_server.dart';

/// The router, the session and its client are the real ones; only the network
/// is not.
void main() {
  late SessionServer server;
  late Session session;
  late GoRouter router;
  late MemoryTokenStore store;

  setUp(() {
    server = SessionServer()
      ..answers['/auth/login'] = (200, SessionServer.user('ada'))
      ..answers['/auth/config'] = (200, {'signupMode': 'open'})
      ..answers['/me'] = (200, SessionServer.user('ada'));
    session = sessionOn(server, store = MemoryTokenStore())..ready = true;
  });

  Future<void> pump(WidgetTester tester, String at) async {
    tester.view
      ..physicalSize = const Size(1200, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    router = buildRouter(session);
    addTearDown(router.dispose);
    router.go(at);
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
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  String address() => router.state.uri.toString();

  Finder field(String label) => find.descendant(
    of: find.widgetWithText(BlockField, label),
    matching: find.byType(TextField),
  );

  Future<void> signIn(WidgetTester tester) async {
    await tester.enterText(field('Email'), 'ada@x.test');
    await tester.enterText(field('Password'), 'pw');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  /// Signed in on the profile with a bio typed, then the server ends it.
  Future<void> endWhileTyping(WidgetTester tester) async {
    await tester.runAsync(() => session.login('ada@x.test', 'pw'));
    await pump(tester, '/profile');
    await tester.enterText(find.byType(TextField).at(1), 'Typed for an hour');
    server.answers['/me'] = (401, {'error': 'no'});
    server.answers['/auth/refresh'] = (401, {'error': 'no'});
    session.api.me().ignore();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  testWidgets('an ended session asks for the password over the page', (
    tester,
  ) async {
    await endWhileTyping(tester);
    expect(address(), '/profile');
    expect(find.text('Your session has ended'), findsOneWidget);
    expect(find.text('Typed for an hour'), findsOneWidget);

    server.answers['/auth/login'] = (401, {'error': 'no'});
    await tester.enterText(field('Password'), 'wrong');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('That is not your current password.'), findsOneWidget);

    server.answers['/auth/login'] = (200, SessionServer.user('ada'));
    await tester.enterText(field('Password'), 'pw');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Your session has ended'), findsNothing);
    expect(find.text('Typed for an hour'), findsOneWidget);
    expect(session.ended, isFalse);
  });

  testWidgets('leaving an ended session goes to the login form', (
    tester,
  ) async {
    await endWhileTyping(tester);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(session.isSignedIn, isFalse);
    expect(find.byType(AuthDoor), findsOneWidget);
    expect(address(), '/login?from=%2Fprofile');
  });

  // Decision 8 of 2026-12-26.
  testWidgets('a sign-out in another tab goes to the login', (tester) async {
    await tester.runAsync(() => session.login('ada@x.test', 'pw'));
    await pump(tester, '/profile');
    await store.delete(); // the other tab
    await tester.runAsync(session.noticeSignOut);
    await tester.pumpAndSettle();
    expect(find.text('Your session has ended'), findsNothing);
    expect(address(), '/login?from=%2Fprofile');
    expect(find.byType(AuthDoor), findsOneWidget);
    expect(session.isSignedIn, isFalse);
  });

  testWidgets('unless text is unsaved: then the page hides and asks', (
    tester,
  ) async {
    await tester.runAsync(() => session.login('ada@x.test', 'pw'));
    await pump(tester, '/profile');
    await tester.enterText(find.byType(TextField).at(1), 'Typed for an hour');
    await store.delete();
    await tester.runAsync(session.noticeSignOut);
    await tester.pumpAndSettle();
    expect(address(), '/profile');
    expect(find.text('Your session has ended'), findsOneWidget);
    expect(find.text('Typed for an hour'), findsNothing);

    await tester.enterText(field('Password'), 'pw');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Typed for an hour'), findsOneWidget);
  });

  group('an emailed sign-in link', () {
    late MemorySettingsStore browser;
    setUp(() {
      emailedPageStore = browser = MemorySettingsStore();
      addTearDown(() => emailedPageStore = SecureSettingsStore());
      server
        ..answers['/auth/magic-link'] = (200, {'ok': true, 'mail': 'accepted'})
        ..answers['/auth/magic-link/consume'] = (
          200,
          SessionServer.user('ada'),
        );
    });

    Future<void> ask(WidgetTester tester, String at) async {
      await pump(tester, at);
      await tester.tap(find.text('Email link'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Email'), 'ada@x.test');
      await tester.tap(find.text('Send sign-in link'));
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester) async {
      router.go('/magic-link?token=T');
      await tester.pumpAndSettle();
    }

    // Decision 9 of 2026-12-26.
    testWidgets('opens the page it was asked for, once', (tester) async {
      await ask(tester, '/profile?x=1');
      await open(tester);
      expect(address(), '/profile?x=1');
      expect(await takeEmailedPage(), '/dashboard');
    });

    testWidgets('asked from the login page, it forgets an older one', (
      tester,
    ) async {
      await ask(tester, '/profile');
      router.go('/login');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use password instead'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Email link'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Email'), 'bob@x.test');
      await tester.tap(find.text('Send sign-in link'));
      await tester.pumpAndSettle();
      expect(await takeEmailedPage(), '/dashboard');
    });

    test('forgets after a day, and opens nothing outside the app', () async {
      Future<String> after(Duration age, String page) {
        final at = DateTime.now().subtract(age).millisecondsSinceEpoch;
        browser.values['insideout_after_email'] = '$at $page';
        return takeEmailedPage();
      }

      expect(await after(const Duration(hours: 23), '/prd/1'), '/prd/1');
      expect(await after(const Duration(hours: 25), '/prd/1'), '/dashboard');
      expect(await after(Duration.zero, 'https://evil.test'), '/dashboard');
      expect(await after(Duration.zero, '//evil.test'), '/dashboard');
    });
  });

  // new3, age11
  testWidgets('a link opened signed out opens after login', (tester) async {
    await pump(tester, '/profile?x=1');
    expect(address(), startsWith('/login?from='));
    await signIn(tester);
    expect(address(), '/profile?x=1');
  });

  // age2
  testWidgets('a server that is away says so at the same address', (
    tester,
  ) async {
    await session.saveTokens(accessOf('ada'), 'r');
    server.offline = true;
    await tester.runAsync(session.hydrate);
    await pump(tester, '/profile');
    expect(address(), '/profile');
    expect(find.textContaining('Network problem'), findsOneWidget);
    server.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(address(), '/profile');
    expect(find.text('ada@x.test'), findsOneWidget);
  });

  // new8, age13
  testWidgets('an unknown address gets a page of the app', (tester) async {
    await tester.runAsync(() => session.login('ada@x.test', 'pw'));
    await pump(tester, '/no-such-page');
    expect(find.text('This page does not exist'), findsOneWidget);
    expect(find.textContaining('GoException'), findsNothing);
    expect(find.text('Dashboard'), findsWidgets);
  });

  // new6: the router wrote the secret back into the address and the history.
  testWidgets('a link gives its secret to the page, not to the address', (
    tester,
  ) async {
    await pump(tester, '/register?invite=SECRET');
    expect(address(), '/register');
    router.go('/reset-password?token=SECRET&lang=en');
    await tester.pumpAndSettle();
    expect(address(), '/reset-password?lang=en');
    expect(find.text('Reset on this page'), findsOneWidget);
  });

  // new16
  testWidgets('unsaved profile edits ask before they go', (tester) async {
    await tester.runAsync(() => session.login('ada@x.test', 'pw'));
    await pump(tester, '/profile');
    router.go('/profile?same');
    await tester.enterText(find.byType(TextField).at(1), 'New bio');
    router.go('/no-such-page');
    await tester.pumpAndSettle();
    expect(find.text('Your changes are not saved.'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.text('New bio'), findsOneWidget);

    // A blank name is marked and not sent.
    server.asked.clear();
    await tester.enterText(field('Display name'), ' ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required'), findsOneWidget);
    expect(server.asked, isEmpty);
    // Saved, nothing is left to ask about.
    await tester.enterText(field('Display name'), 'Ada');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    router.go('/no-such-page');
    await tester.pumpAndSettle();
    expect(find.text('This page does not exist'), findsOneWidget);
  });

  // new15
  testWidgets('the login door is an address, so Back closes it', (
    tester,
  ) async {
    await pump(tester, '/');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(address(), '/login');
    expect(find.byType(AuthDoor), findsOneWidget);
  });
}
