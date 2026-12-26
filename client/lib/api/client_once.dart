part of 'client.dart';

/// Gives each request that creates something a key, so that the server makes it
/// once. A press whose answer was lost keeps its key: the same request again
/// gets the first answer. Once answered the key is forgotten, and the same text
/// is something new.
class _CreateOnce extends Interceptor {
  /// Only what creates. A move such as "approve" or "delegate" may be repeated on
  /// purpose, and there the answer to the first one would hide the second.
  static final _creates = RegExp(
    r'^/(workspaces'
    r'|workspaces/[^/]+/(ideas|projects)'
    r'|ideas/[^/]+/convert'
    r'|projects/[^/]+/(updates|roadmap)'
    r'|prds/[^/]+/(commit|revisions|build/confirm)'
    r'|roadmap/[^/]+/(expand/confirm|evidence)'
    r'|conversations/[^/]+/images'
    r'|changes/[^/]+/decision'
    r'|agent/proposals/[^/]+/decision)$',
  );
  static final _random = Random.secure();

  /// The keys of the requests without an answer, by path and body.
  final _lost = <String, String>{};

  String? _press(RequestOptions o) =>
      o.method == 'POST' && _creates.hasMatch(o.path)
      ? '${o.path} ${jsonEncode(o.data)}'
      : null;

  static String _newKey() => [
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final press = _press(options);
    if (press != null) {
      // One is there already when the request goes out again after a 401.
      options.headers[req.idempotencyHeader] ??= _lost[press] ?? _newKey();
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final running = switch (response.data) {
      {'code': 'request_running'} => true,
      _ => false,
    };
    if (!running) _lost.remove(_press(response.requestOptions));
    handler.next(response);
  }

  /// No answer, or a 5xx, which may be a proxy's word about a lost one.
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final press = _press(err.requestOptions);
    final key = err.requestOptions.headers[req.idempotencyHeader];
    if (press != null && key is String) _lost[press] = key;
    handler.next(err);
  }
}
