import 'package:flutter/foundation.dart';

import '../api/client.dart';
import '../api/errors.dart';
import '../api/models.dart';
import 'token_store.dart';

const defaultApiBase = String.fromEnvironment(
  'API_BASE',
  defaultValue: 'http://127.0.0.1:27180/api/v1',
);

// Names that mean this device, or the Android emulator's alias for its host.
const _loopbackHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};

/// A release build must not send the bearer and refresh tokens in clear text
/// (rv4-FR-F212, F209, F11). android:usesCleartextTraffic and a network
/// security config govern the platform HTTP stack only; dio runs on dart:io
/// sockets and never reads them, so a manifest alone left
/// `--dart-define=API_BASE=http://<lan host>/...` working. This is the guard:
/// it throws unless [base] is https, a plain path (the web build, same origin
/// behind nginx) or http to this device. Debug and profile builds keep every
/// base for the dev loop. [releaseMode] is injectable because `flutter test`
/// is always a debug build. The message leaves [base] out: it may hold a login.
void checkApiBase(String base, {bool releaseMode = kReleaseMode}) {
  if (!releaseMode) return;
  final uri = Uri.tryParse(base);
  final ok =
      uri != null &&
      switch (uri.scheme) {
        'https' => true,
        'http' => _loopbackHosts.contains(uri.host),
        '' => !uri.hasAuthority,
        _ => false,
      };
  if (ok) return;
  throw StateError(
    'API_BASE must be an https URL in a release build (or http to localhost, '
    '127.0.0.1, ::1 or 10.0.2.2). dart:io ignores android:usesCleartextTraffic, '
    'so nothing else keeps the bearer and refresh tokens off the network in '
    'clear text. Rebuild with --dart-define=API_BASE=https://<server>/api/v1.',
  );
}

class Session extends ChangeNotifier {
  Session({
    TokenStore? store,
    TokenStore? tabStore,
    String? apiBase,
    Future<UserProfile> Function()? fetchMe,
    Future<void> Function()? refreshSession,
    bool releaseMode = kReleaseMode,
  }) : _store = store ?? SecureTokenStore(),
       _tabStore = tabStore ?? TabTokenStore() {
    _fetchMe = fetchMe;
    _refreshSession = refreshSession;
    final base = apiBase ?? defaultApiBase;
    checkApiBase(base, releaseMode: releaseMode);
    api = ApiClient(
      baseUrl: base,
      readAccess: readAccessToken,
      readRefresh: readRefreshToken,
      writeTokens: saveTokens,
      clearTokens: _end,
    );
  }

  final TokenStore _store;

  /// Holds the pair instead of [_store] while "Remember me" is off.
  final TokenStore _tabStore;
  // Non-final for widget tests: a page under test can inject a fake.
  late ApiClient api;
  late final Future<UserProfile> Function()? _fetchMe;
  late final Future<void> Function()? _refreshSession;

  UserProfile? user;
  bool ready = false;

  /// Why a stored login could not be checked at start (offline, a server
  /// fault). It may still be good, so nobody is sent to sign in for it.
  Object? unreachable;

  /// The server refused to go on with the session of someone at work. [user]
  /// stays, so their page and what they typed in it do too; no request carries
  /// a token until [signInAgain] or [clear].
  bool ended = false;

  /// [ended] because of a sign-out in another tab: what the page shows is then
  /// hidden until they are back.
  bool endedElsewhere = false;

  bool _persistSession = true;
  bool _stored = true; // false while the store does not hold the pair
  String? _memAccess;
  String? _memRefresh;

  bool get isSignedIn => user != null;

  TokenStore get _current => _persistSession ? _store : _tabStore;

  Future<String?> readAccessToken() async => (await _tokens())?.access;

  Future<String?> readRefreshToken() async => (await _tokens())?.refresh;

  /// The pair to use now. Another tab may have renewed it in the shared store,
  /// and offering a spent refresh token again ends the session in every tab,
  /// so the store wins unless it holds someone else's. Emptied by another tab,
  /// it ends this session too.
  Future<TokenPair?> _tokens() async {
    if (ended) return null;
    final stored = _stored ? await _read(_current) : null;
    if (stored == null) {
      await noticeSignOut();
      if (ended) return null;
    }
    final (access, refresh) = (_memAccess, _memRefresh);
    if (stored != null &&
        (access == null || tokenUser(access) == tokenUser(stored.access))) {
      return stored;
    }
    if (access == null || refresh == null) return null;
    return TokenPair(access, refresh);
  }

  Future<TokenPair?> _read(TokenStore store) async {
    try {
      final access = await store.readAccess() ?? '';
      final refresh = await store.readRefresh() ?? '';
      return access.isEmpty ? null : TokenPair(access, refresh);
    } catch (_) {
      return null;
    }
  }

  /// Whether another tab emptied the shared store. A store that cannot be read
  /// says nothing, and the one of this tab alone is never emptied elsewhere.
  Future<bool> _signedOutElsewhere() async {
    if (user == null || _memAccess == null || !_persistSession || !_stored) {
      return false;
    }
    try {
      return (await _store.readAccess() ?? '').isEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Ends the session here too once it was signed out in another tab.
  Future<void> noticeSignOut() async {
    if (!ended && await _signedOutElsewhere()) await _end();
  }

  Future<UserProfile> _me() => (_fetchMe ?? api.me)();

  Future<void> _refresh() => (_refreshSession ?? api.refresh)();

  Future<void> hydrate() async {
    Object? failure;
    try {
      await _hydrate().timeout(const Duration(seconds: 15));
    } on Object catch (e) {
      user = null;
      if (e is ApiException && (e.status == 401 || e.status == 403)) {
        await clear();
      } else if (_memAccess != null) {
        failure = e;
      }
    } finally {
      unreachable = failure;
      ready = true;
      notifyListeners();
    }
  }

  Future<void> _hydrate() async {
    var pair = await _read(_tabStore);
    _persistSession = pair == null;
    pair ??= await _read(_store);
    if (pair == null) {
      user = null;
      return;
    }
    _memAccess = pair.access;
    _memRefresh = pair.refresh;
    try {
      user = await _me();
    } catch (_) {
      await _refresh();
      user = await _me();
    }
  }

  Future<void> saveTokens(String access, String refresh) async {
    _memAccess = access;
    _memRefresh = refresh;
    _stored = false; // until it is
    try {
      await _current.write(access, refresh);
      _stored = true;
    } catch (_) {
      // On plain-HTTP non-localhost web origins, crypto.subtle is unavailable;
      // keep the tokens in memory for this tab rather than failing login.
    }
  }

  Future<void> applyAuthProfile(
    UserProfile profile, {
    bool rememberMe = true,
  }) async {
    _persistSession = rememberMe;
    try {
      await (rememberMe ? _tabStore : _store).delete();
    } catch (_) {}
    final pair = tokensFromAuthBody({
      'accessToken': profile.accessToken,
      'refreshToken': profile.refreshToken,
    });
    if (pair != null) {
      await saveTokens(pair.access, pair.refresh);
    }
    user = profile;
    ended = false;
    endedElsewhere = false;
    unreachable = null;
    notifyListeners();
  }

  Future<void> applyRefreshBody(Map<String, dynamic> body) async {
    final pair = tokensFromRefreshBody(body);
    await saveTokens(pair.access, pair.refresh);
  }

  Future<void> register(
    String email,
    String password,
    String username, {
    String inviteCode = '',
  }) async {
    await applyAuthProfile(
      await api.register(email, password, username, inviteCode: inviteCode),
    );
  }

  Future<void> login(
    String email,
    String password, {
    bool rememberMe = true,
  }) async {
    await applyAuthProfile(
      await api.login(email, password),
      rememberMe: rememberMe,
    );
  }

  /// Goes on with an [ended] session as the same person.
  Future<void> signInAgain(String password) =>
      login(user!.email, password, rememberMe: _persistSession);

  /// Signs in from an emailed magic-link token — same session state as a
  /// password login once the server accepts the token.
  Future<void> consumeMagicLink(String token) async {
    await applyAuthProfile(await api.consumeMagicLink(token));
  }

  /// Signs in with an emailed 6-digit code — same session state as a
  /// password login once the server accepts the code.
  Future<void> loginWithCode(String email, String code) async {
    await applyAuthProfile(await api.verifyLoginCode(email, code));
  }

  Future<void> logout() async {
    user = null; // on purpose: this is no session that [_end]s under someone
    try {
      await api.logout();
    } finally {
      await clear();
    }
  }

  Future<void> applyUser(UserProfile profile) async {
    user = profile;
    notifyListeners();
  }

  /// The server refuses this session for good. The page of someone at work stays
  /// ([ended]), and so does the stored pair: without it the other tabs would
  /// take this for a sign-out.
  Future<void> _end() async {
    if (user == null) return clear();
    if (!ended) {
      endedElsewhere = await _signedOutElsewhere();
      ended = true;
    }
    notifyListeners();
  }

  Future<void> clear() async {
    user = null;
    ended = false;
    endedElsewhere = false;
    unreachable = null;
    _memAccess = null;
    _memRefresh = null;
    _persistSession = true;
    _stored = true;
    for (final store in [_store, _tabStore]) {
      try {
        await store.delete();
      } catch (_) {}
    }
    notifyListeners();
  }
}
