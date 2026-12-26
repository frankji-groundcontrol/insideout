import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/session/auth_redirect.dart';

void main() {
  test('does not redirect until hydrate has finished', () {
    expect(
      authRedirect(ready: false, signedIn: false, location: '/dashboard'),
      isNull,
    );
  });

  test('signed-out users may visit landing login and register only', () {
    expect(authRedirect(ready: true, signedIn: false, location: '/'), isNull);
    expect(
      authRedirect(ready: true, signedIn: false, location: '/login'),
      isNull,
    );
    expect(
      authRedirect(ready: true, signedIn: false, location: '/register'),
      isNull,
    );
    expect(
      authRedirect(ready: true, signedIn: false, location: '/forgot-password'),
      isNull,
    );
    expect(
      authRedirect(ready: true, signedIn: false, location: '/reset-password'),
      isNull,
    );
    expect(
      authRedirect(ready: true, signedIn: false, location: '/magic-link'),
      isNull,
    );
    expect(
      authRedirect(ready: true, signedIn: false, location: '/dashboard'),
      '/login',
    );
    expect(
      authRedirect(ready: true, signedIn: false, location: '/workspace/1'),
      '/login?from=%2Fworkspace%2F1',
    );
    expect(
      authRedirect(ready: true, signedIn: false, location: '/prd/1'),
      '/login?from=%2Fprd%2F1',
    );
  });

  test('the page asked for opens after signing in, its query included', () {
    final login = authRedirect(
      ready: true,
      signedIn: false,
      location: '/projects/p/roadmap?view=bands&ask=1',
    );
    expect(
      authRedirect(ready: true, signedIn: true, location: login!),
      '/projects/p/roadmap?view=bands&ask=1',
    );
  });

  test('only a page of this app is taken as the way back', () {
    for (final from in [
      'https://evil.example/x',
      '//evil.example',
      r'/\evil.example',
      'javascript:alert(1)',
      'dashboard',
      '',
      '/login',
      '/magic-link',
    ]) {
      final at = Uri(path: '/login', queryParameters: {'from': from});
      expect(afterSignIn(at), '/dashboard', reason: from);
    }
    expect(afterSignIn(null), '/dashboard');
  });

  test('a login that could not be checked keeps its address', () {
    expect(
      authRedirect(
        ready: true,
        signedIn: false,
        unreachable: true,
        location: '/prd/1',
      ),
      isNull,
    );
  });

  test('signed-in users are sent away from login and register', () {
    expect(
      authRedirect(ready: true, signedIn: true, location: '/login'),
      '/dashboard',
    );
    expect(
      authRedirect(ready: true, signedIn: true, location: '/register'),
      '/dashboard',
    );
    expect(
      authRedirect(ready: true, signedIn: true, location: '/dashboard'),
      isNull,
    );
    expect(authRedirect(ready: true, signedIn: true, location: '/'), isNull);
  });
}
