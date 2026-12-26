import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/auth/auth_door.dart';
import 'package:insideout/features/auth/auth_form.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/session/token_store.dart';
import 'package:provider/provider.dart';

class _LoginApi extends ApiClient {
  _LoginApi()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  @override
  Future<bool> authMailEnabled() async => true;

  @override
  Future<UserProfile> login(String email, String password) async => UserProfile(
    id: 'u1',
    email: email,
    username: 'Demo',
    bio: '',
    keywords: const [],
    accessToken: 'acc-1',
    refreshToken: 'ref-1',
  );
}

class _ThrowingTokenStore implements TokenStore {
  @override
  Future<String?> readAccess() =>
      Future.error(UnsupportedError('crypto.subtle unavailable'));

  @override
  Future<String?> readRefresh() =>
      Future.error(UnsupportedError('crypto.subtle unavailable'));

  @override
  Future<void> write(String access, String refresh) =>
      Future.error(UnsupportedError('crypto.subtle unavailable'));

  @override
  Future<void> delete() =>
      Future.error(UnsupportedError('crypto.subtle unavailable'));
}

void main() {
  test('login with rememberMe=true persists tokens to store', () async {
    final store = MemoryTokenStore();
    final session = Session(store: store)..api = _LoginApi();

    await session.login('demo@insideout.local', 'secret123', rememberMe: true);

    expect(session.isSignedIn, isTrue);
    expect(await store.readAccess(), 'acc-1');
    expect(await store.readRefresh(), 'ref-1');
  });

  test('login with rememberMe=false keeps tokens in memory only', () async {
    final store = MemoryTokenStore()
      ..access = 'old-acc'
      ..refresh = 'old-ref';
    final session = Session(store: store)..api = _LoginApi();

    await session.login('demo@insideout.local', 'secret123', rememberMe: false);

    expect(session.isSignedIn, isTrue);
    expect(await store.readAccess(), isNull);
    expect(await store.readRefresh(), isNull);
    expect(await session.readAccessToken(), 'acc-1');
    expect(await session.readRefreshToken(), 'ref-1');
  });

  test('login still succeeds in memory when secure storage throws '
      '(e.g. plain HTTP LAN origin)', () async {
    final session = Session(store: _ThrowingTokenStore())..api = _LoginApi();

    await session.login('demo@insideout.local', 'secret123');

    expect(session.isSignedIn, isTrue);
    expect(await session.readAccessToken(), 'acc-1');
  });

  testWidgets('login form shows Remember me checkbox checked by default', (
    tester,
  ) async {
    final session = Session(store: MemoryTokenStore())
      ..ready = true
      ..api = _LoginApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AuthForm(prompt: AuthPrompt.login)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Remember me'), findsOneWidget);
    final checkboxTop = tester.getTopLeft(find.text('Remember me')).dy;
    final passwordBottom = tester.getBottomLeft(find.text('Password')).dy;
    final loginTop = tester.getTopLeft(find.text('Log in')).dy;
    expect(checkboxTop, greaterThan(passwordBottom));
    expect(checkboxTop, lessThan(loginTop));

    // Enter in the password field logs in, as the button does.
    await tester.enterText(find.byType(TextField).first, 'demo@x.test');
    await tester.enterText(find.byType(TextField).last, 'secret123');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(session.isSignedIn, isTrue);
  });
}
