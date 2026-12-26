import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/session/token_store.dart';

import '_session_server.dart';

class _FlakyStore extends MemoryTokenStore {
  bool broken = false;

  @override
  Future<String?> readAccess() async =>
      broken ? throw StateError('cannot decrypt') : access;
}

void main() {
  late SessionServer server;
  late MemoryTokenStore store;

  setUp(() {
    server = SessionServer()
      ..answers['/auth/login'] = (200, SessionServer.user('ada'))
      ..answers['/me'] = (200, SessionServer.user('ada'));
    store = MemoryTokenStore();
  });

  Future<Session> signedIn({bool rememberMe = true, TokenStore? tab}) async {
    final session = sessionOn(server, store, tab: tab);
    await session.login('ada@x.test', 'pw', rememberMe: rememberMe);
    return session;
  }

  void endAll() {
    server.answers['/me'] = (401, {'error': 'no'});
    server.answers['/auth/refresh'] = (401, {'error': 'no'});
  }

  // age1: a refused refresh emptied the session, the router left the page and
  // the text typed there was gone.
  test(
    'a session ended at work keeps its person until they are back',
    () async {
      final session = await signedIn();
      endAll();
      await expectLater(session.api.me(), throwsA(anything));

      expect(session.isSignedIn, isTrue);
      expect(session.ended, isTrue);
      expect(session.endedElsewhere, isFalse);
      // Nothing goes out in their name meanwhile.
      expect(await session.readAccessToken(), isNull);
      expect(await session.readRefreshToken(), isNull);

      await session.signInAgain('pw');
      expect(session.ended, isFalse);
      expect(await session.readAccessToken(), accessOf('ada'));
    },
  );

  // R1.2, R7.4: the access token still worked, so the page stayed and saved.
  for (final (how, notice) in <(String, Future<void> Function(Session))>[
    ('by the next request', (s) => s.api.me().then((_) {}, onError: (_) {})),
    ('by the storage event', (s) => s.noticeSignOut()),
  ]) {
    test('a sign-out in another tab is noticed $how', () async {
      final session = await signedIn();
      server.asked.clear();
      await store.delete(); // the other tab
      await notice(session);
      expect(session.ended, isTrue);
      expect(session.endedElsewhere, isTrue);
      expect(server.asked.where((a) => !a.endsWith(' -')), isEmpty);
    });
  }

  test('a store that fails or is of this tab alone is no sign-out', () async {
    final flaky = _FlakyStore();
    final session = sessionOn(server, flaky);
    await session.login('ada@x.test', 'pw');
    flaky.broken = true;
    expect(await session.readAccessToken(), accessOf('ada'));

    final tab = MemoryTokenStore();
    final alone = await signedIn(rememberMe: false, tab: tab);
    await tab.delete(); // storage is blocked: nothing was kept
    expect(await alone.readAccessToken(), accessOf('ada'));
    expect(session.ended || alone.ended, isFalse);
  });

  test('signing out on purpose ends in no dialog', () async {
    final session = await signedIn();
    final seen = <bool>[];
    session.addListener(() => seen.add(session.ended));
    await session.logout();
    expect(session.isSignedIn, isFalse);
    expect(seen, isNot(contains(true)));
    expect(await store.readRefresh(), isNull);
  });

  // The refresh token works once: with its own stale copy a second tab ended
  // the session in both.
  test('a pair another tab renewed is used, not the spent copy', () async {
    final session = await signedIn();
    await store.write(accessOf('ada', 2), 'r-from-other-tab');
    expect(await session.readRefreshToken(), 'r-from-other-tab');
    expect(await session.readAccessToken(), accessOf('ada', 2));
  });

  test("another account's pair in the shared store is left alone", () async {
    final session = await signedIn();
    await store.write(accessOf('bob'), 'r-bob');
    expect(await session.readRefreshToken(), 'r-ada-login');
  });

  // new10
  test(
    'without Remember me a reload keeps the login, a new tab has none',
    () async {
      final tab = MemoryTokenStore();
      await signedIn(rememberMe: false, tab: tab);
      expect(await store.readAccess(), isNull);

      final reloaded = sessionOn(server, store, tab: tab);
      await reloaded.hydrate();
      expect(reloaded.isSignedIn, isTrue);
      // A renewed pair stays in the tab too.
      await reloaded.saveTokens(accessOf('ada', 2), 'r-2');
      expect(await store.readAccess(), isNull);
      expect(await tab.readRefresh(), 'r-2');

      final other = sessionOn(server, store);
      await other.hydrate();
      expect(other.isSignedIn, isFalse);

      await reloaded.clear();
      expect(await tab.readAccess(), isNull);
    },
  );

  // age2
  for (final (name, away) in [
    ('a server fault', (SessionServer s) => s.other = (500, {'error': 'x'})),
    ('no connection', (SessionServer s) => s.offline = true),
  ]) {
    test('$name at start keeps the login and says so', () async {
      await store.write(accessOf('ada'), 'r');
      server.answers.clear();
      away(server);
      final session = sessionOn(server, store);
      await session.hydrate();
      expect(session.unreachable, isNotNull);
      expect(session.isSignedIn, isFalse);
      expect(await store.readRefresh(), 'r');

      server
        ..offline = false
        ..answers['/me'] = (200, SessionServer.user('ada'));
      await session.hydrate();
      expect(session.unreachable, isNull);
      expect(session.isSignedIn, isTrue);
    });
  }

  test('a refused login at start is over, not unreachable', () async {
    await store.write(accessOf('ada'), 'r');
    endAll();
    final session = sessionOn(server, store);
    await session.hydrate();
    expect(session.unreachable, isNull);
    expect(session.isSignedIn, isFalse);
    expect(await store.readRefresh(), isNull);
  });
}
