import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/session/token_store.dart';

/// An access token of [user], as the server signs them; [n] tells two apart.
String accessOf(String user, [int n = 1]) =>
    'h.${base64Url.encode(utf8.encode('{"sub":"$user","n":$n}'))}.s';

/// The server behind a real [Session]: answers by path, and keeps what was
/// asked. A path without an answer gets [other].
class SessionServer implements HttpClientAdapter {
  final answers = <String, (int, Object)>{};
  (int, Object) other = (200, <String, Object?>{});
  bool offline = false;
  final asked = <String>[];
  final refreshes = <String?>[];

  static Map<String, Object?> user(String id) => {
    'id': id,
    'email': '$id@x.test',
    'username': id,
    'bio': '',
    'keywords': <String>[],
    'accessToken': accessOf(id),
    'refreshToken': 'r-$id-login',
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add('${options.path} ${options.headers['Authorization'] ?? '-'}');
    if (options.path == '/auth/refresh') {
      refreshes.add((options.data as Map)['refreshToken'] as String?);
    }
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    final (status, body) = answers[options.path] ?? other;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Session sessionOn(SessionServer server, TokenStore store, {TokenStore? tab}) {
  final session = Session(
    store: store,
    tabStore: tab ?? MemoryTokenStore(),
    apiBase: 'http://127.0.0.1:9/api/v1',
  );
  session.api.dioForTests.httpClientAdapter = server;
  return session;
}
