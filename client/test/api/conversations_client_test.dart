import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';

import '../features/project/_expand_fixture_helpers.dart';

const _old = {
  'id': 'c1',
  'prdId': 'p1',
  'stage': 'clarify',
  'status': 'active',
};
const _chat =
    '{"id":"c1","prdId":"p1","stage":"clarify","status":"active",'
    '"title":"Goals","lastMessageAt":"2026-12-25T10:00:00Z"}';
const _prd =
    '{"id":"p1","workspaceId":"w1","title":"T","sections":{"goals":"old"},'
    '"status":"draft","currentRevision":1,"updatedAt":"2026-12-25T10:00:00Z"}';

void main() {
  test('a conversation without the new fields parses', () {
    final got = Conversation.fromJson(_old);
    expect(got.title, '');
    expect(got.lastMessageAt, '');
  });

  test('copyWith keeps the title and the time of the last message', () {
    final got = Conversation.fromJson({
      ..._old,
      'title': 'Goals',
      'lastMessageAt': '2026-12-25T10:00:00Z',
    }).copyWith(stage: 'draft');
    expect(got.stage, 'draft');
    expect(got.title, 'Goals');
    expect(got.lastMessageAt, '2026-12-25T10:00:00Z');
  });

  test('a message parses its changes, and none from an older server', () {
    const message = {'id': 'm1', 'role': 'assistant', 'content': ''};
    expect(ChatMessage.fromJson(message).changes, isEmpty);
    final got = ChatMessage.fromJson({
      ...message,
      'changes': [
        {'id': 'w1', 'section': 'goals', 'undone': true},
        {'id': 'w2', 'section': 'risks'},
      ],
    }).changes;
    expect(
      [for (final c in got) (c.id, c.section, c.undone)],
      [('w1', 'goals', true), ('w2', 'risks', false)],
    );
  });

  test('pictures parse, and none from an older server', () {
    const message = {'id': 'm1', 'role': 'user', 'content': ''};
    expect(ChatMessage.fromJson(message).images, isEmpty);
    const image = {'id': 'i1', 'width': 4, 'height': 3};
    final got = ChatMessage.fromJson({
      ...message,
      'images': [image],
    });
    expect(got.images.single.toJson(), image);
    expect(Conversation.fromJson(_old).seesImages, isFalse);
    final sees = Conversation.fromJson({..._old, 'seesImages': true});
    expect(sees.copyWith(stage: 'draft').seesImages, isTrue);
  });

  test('a picture is posted as it is, and refused by its code', () async {
    const path = '/api/v1/conversations/c1/images';
    final server = ServerFixtures({
      'POST $path': (201, '{"id":"i1","width":4,"height":3}'),
      'GET $path/i1': (200, 'JPEG'),
    });
    final jpeg = Uint8List.fromList([255, 216, 255]);
    final got = await clientOver(server).uploadChatImage('c1', jpeg);
    expect((got.id, got.width, got.height), ('i1', 4, 3));
    expect(server.requests.single.data, jpeg);
    expect(
      server.requests.single.headers['content-type'],
      'image/jpeg',
      reason: 'not the JSON of every other call',
    );
    expect(utf8.decode(await clientOver(server).chatImage('c1', 'i1')), 'JPEG');
    await expectLater(
      clientOver(server).chatImage('c1', 'gone'),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)),
    );

    server.routes['POST $path'] = (409, '{"error":"x","code":"picture_quota"}');
    await expectLater(
      clientOver(server).uploadChatImage('c1', jpeg),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'picture_quota'),
      ),
    );
  });

  test('listing reads the chats of the PRD', () async {
    final server = ServerFixtures({
      'GET /api/v1/prds/p1/conversations': (200, '[$_chat]'),
    });
    final got = await clientOver(server).listConversations('p1');
    expect(got.single.title, 'Goals');
    expect(got.single.lastMessageAt, '2026-12-25T10:00:00Z');
  });

  test('a search sends its words and reads where they were found', () async {
    final server = ServerFixtures({
      'GET /api/v1/prds/p1/conversations': (
        200,
        '[{"id":"c1","prdId":"p1","stage":"clarify","status":"active","match":"…the offline mode"}]',
      ),
    });
    final got = await clientOver(
      server,
    ).listConversations('p1', search: 'offline 笔记');
    expect(server.requests.single.queryParameters, {'q': 'offline 笔记'});
    expect(got.single.match, '…the offline mode');
  });

  test('a new chat is posted with the locale', () async {
    final server = ServerFixtures({
      'POST /api/v1/prds/p1/conversations': (201, _chat),
    });
    final got = await clientOver(server).newConversation('p1', 'zh-CN');
    expect(got.id, 'c1');
    expect(server.requests.single.data, {'locale': 'zh-CN'});
  });

  test('a rename sends the title, also an empty one', () async {
    final server = ServerFixtures({
      'PATCH /api/v1/conversations/c1': (200, _chat),
    });
    final got = await clientOver(server).renameConversation('c1', '');
    expect(got.title, 'Goals');
    expect(server.requests.single.data, {'title': ''});
  });

  test('a delete accepts the empty 204', () async {
    final server = ServerFixtures({
      'DELETE /api/v1/conversations/c1': (204, ''),
    });
    await clientOver(server).deleteConversation('c1');
    expect(server.calls, ['DELETE /api/v1/conversations/c1']);
    expect(server.requests.single.data, isNull);
  });

  test('an undo sends no body and answers with the PRD', () async {
    final server = ServerFixtures({
      'POST /api/v1/conversations/c1/writes/w1/undo': (200, _prd),
    });
    final got = await clientOver(server).undoPrdWrite('c1', 'w1');
    expect(got.sections['goals'], 'old');
    expect(server.requests.single.data, isNull);
  });
}
