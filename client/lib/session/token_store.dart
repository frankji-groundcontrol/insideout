import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/errors.dart';
import '../coach_agent/draft_store_stub.dart'
    if (dart.library.ui_web) '../coach_agent/draft_store_web.dart';

class TokenPair {
  const TokenPair(this.access, this.refresh);

  final String access;
  final String refresh;
}

/// Reads top-level tokens from login/register JSON (same shape as [UserProfile]).
TokenPair? tokensFromAuthBody(Map<String, dynamic> body) {
  final access = body['accessToken'] as String?;
  final refresh = body['refreshToken'] as String?;
  if (access == null || access.isEmpty || refresh == null || refresh.isEmpty) {
    return null;
  }
  return TokenPair(access, refresh);
}

/// Reads tokens from POST /auth/refresh JSON `{ok, accessToken, refreshToken}`.
TokenPair tokensFromRefreshBody(Map<String, dynamic> body) {
  final access = body['accessToken'] as String?;
  final refresh = body['refreshToken'] as String?;
  if (access == null || access.isEmpty || refresh == null || refresh.isEmpty) {
    throw ApiException('invalid refresh response');
  }
  return TokenPair(access, refresh);
}

/// Whose access token [jwt] is; null when it does not say.
String? tokenUser(String jwt) {
  try {
    final claims = base64Url.normalize(jwt.split('.')[1]);
    return (jsonDecode(utf8.decode(base64Url.decode(claims))) as Map)['sub']
        as String?;
  } catch (_) {
    return null;
  }
}

abstract class TokenStore {
  Future<String?> readAccess();
  Future<String?> readRefresh();
  Future<void> write(String access, String refresh);
  Future<void> delete();
}

class MemoryTokenStore implements TokenStore {
  String? access;
  String? refresh;

  @override
  Future<String?> readAccess() async => access;

  @override
  Future<String?> readRefresh() async => refresh;

  @override
  Future<void> write(String access, String refresh) async {
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<void> delete() async {
    access = null;
    refresh = null;
  }
}

/// For "Remember me" off: the pair lives in this browser tab, reloads
/// included, and goes with it (off the web: with the app).
class TabTokenStore implements TokenStore {
  @override
  Future<String?> readAccess() async => readDraft(SecureTokenStore.accessKey);

  @override
  Future<String?> readRefresh() async => readDraft(SecureTokenStore.refreshKey);

  @override
  Future<void> write(String access, String refresh) async {
    writeDraft(SecureTokenStore.accessKey, access);
    writeDraft(SecureTokenStore.refreshKey, refresh);
  }

  @override
  Future<void> delete() async {
    writeDraft(SecureTokenStore.accessKey, null);
    writeDraft(SecureTokenStore.refreshKey, null);
  }
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const accessKey = 'insideout_access';
  static const refreshKey = 'insideout_refresh';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readAccess() => _storage.read(key: accessKey);

  @override
  Future<String?> readRefresh() => _storage.read(key: refreshKey);

  @override
  Future<void> write(String access, String refresh) async {
    await _storage.write(key: accessKey, value: access);
    await _storage.write(key: refreshKey, value: refresh);
  }

  @override
  Future<void> delete() async {
    await _storage.delete(key: accessKey);
    await _storage.delete(key: refreshKey);
  }
}
