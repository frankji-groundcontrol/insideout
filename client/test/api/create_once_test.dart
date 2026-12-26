import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/requests.dart' show idempotencyHeader;

/// Answers each request with the next of [answers] (null: no answer in time)
/// and keeps the key it came with.
class _Server implements HttpClientAdapter {
  _Server(this.answers);

  final List<(int, Object)?> answers;
  final keys = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    keys.add(options.headers[idempotencyHeader] as String?);
    final answer = answers.removeAt(0);
    if (answer == null) {
      throw DioException.receiveTimeout(
        timeout: const Duration(seconds: 30),
        requestOptions: options,
      );
    }
    return ResponseBody.fromString(
      jsonEncode(answer.$2),
      answer.$1,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _idea = {'id': 'i', 'workspaceId': 'w', 'title': 't', 'content': 'c'};

void main() {
  late _Server server;
  late ApiClient api;

  void serve(List<(int, Object)?> answers) {
    server = _Server(answers);
    api = ApiClient(
      baseUrl: 'http://127.0.0.1:9/api/v1',
      readAccess: () async => 'a',
      readRefresh: () async => 'r',
      writeTokens: (_, _) async {},
      clearTokens: () async {},
    )..dioForTests.httpClientAdapter = server;
  }

  Future<void> press([String title = 't']) =>
      api.createIdea('w', title, 'c').then((_) {}, onError: (_) {});

  test('a press whose answer was lost keeps its key until answered', () async {
    serve([
      null, // too late
      (502, {'error': 'proxy'}),
      (409, {'error': 'x', 'code': 'request_running'}),
      (201, _idea),
      (201, _idea),
    ]);
    for (var i = 0; i < 5; i++) {
      await press();
    }
    final first = server.keys.first;
    expect(first, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(server.keys.sublist(0, 4), everyElement(first));
    // The same text once more, on purpose.
    expect(server.keys.last, isNot(first));
  });

  test('another text is another press', () async {
    serve([null, (201, _idea)]);
    await press();
    await press('u');
    expect(server.keys.toSet(), hasLength(2));
  });

  test('the retry after a renewed login keeps the key', () async {
    serve([
      (401, {'error': 'x'}),
      (200, {'accessToken': 'a2', 'refreshToken': 'r2'}),
      (201, _idea),
    ]);
    await press();
    expect(server.keys[1], isNull); // the refresh
    expect(server.keys[2], server.keys[0]);
  });

  test('what creates nothing carries no key', () async {
    serve([(200, {}), (200, {})]);
    await api.updatePrdStatus('p', 'reviewing').then((_) {}, onError: (_) {});
    await api.agentToken().then((_) {}, onError: (_) {});
    expect(server.keys, [null, null]);
  });
}
