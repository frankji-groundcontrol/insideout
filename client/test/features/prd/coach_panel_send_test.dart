import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/api/sse.dart';
import 'package:insideout/features/prd/coach_panel.dart';
import 'package:insideout/features/prd/coach_picture.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

import 'coach_agent_harness.dart'
    show chat, composer, leave, onePixel, typeAndSend;

// What the page asks of the server's coach around a send; the browser's coach
// has the same in coach_agent_send_test.dart.
class _Api extends ApiClient {
  _Api()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  final sent = <String>[];
  Completer<void>? gate;

  @override
  Future<Uint8List> chatImage(String chat, String imageId) async => onePixel;

  @override
  Future<void> sendCoach(
    String conversationId,
    String content,
    CoachHandlers handlers, {
    Future<void>? stop,
  }) async {
    sent.add(content);
    await gate?.future;
  }
}

void main() {
  late _Api api;
  late List<bool> busy;
  setUp(() {
    api = _Api();
    busy = [];
  });

  Future<void> pump(
    WidgetTester tester, {
    List<ChatMessage> messages = const [],
    Future<bool> Function()? beforeSend,
    Future<void> Function(String)? undo,
  }) async {
    await tester.binding.setSurfaceSize(const Size(800, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => Session()
              ..api = api
              ..user = UserProfile(
                id: 'phone-user',
                email: 'a@b.c',
                username: 'tester',
                bio: '',
                keywords: const [],
              ),
          ),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CoachPanel(
              prdId: 'p1',
              conversation: Conversation(
                id: 'c1',
                prdId: 'p1',
                stage: 'clarify',
                status: 'active',
              ),
              messages: messages,
              onPrdUpdated: () async {},
              onStageChanged: (_) {},
              onBeforeSend: beforeSend,
              onBusy: busy.add,
              onUndoWrite: undo,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the pictures of a chat but offers to add none', (
    tester,
  ) async {
    await pump(
      tester,
      messages: [
        ChatMessage(
          id: 'm1',
          role: 'user',
          content: '',
          images: const [MessageImage(id: 'i1', width: 4, height: 3)],
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.byType(CoachPicture), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byTooltip('Add a picture'), findsNothing);
  });

  testWidgets('the page refuses: nothing is sent and the text stays', (
    tester,
  ) async {
    await pump(tester, beforeSend: () async => false);
    await typeAndSend(tester, 'Hello');
    expect(api.sent, isEmpty);
    expect(composer(tester).text, 'Hello');
    expect(busy, [true, false]);
  });

  testWidgets('two quick taps send once, and it reports busy meanwhile', (
    tester,
  ) async {
    final saved = Completer<bool>();
    await pump(tester, beforeSend: () => saved.future);
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.tap(find.byTooltip('Send'));
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(busy, [true]);
    saved.complete(true);
    await tester.pumpAndSettle();
    expect(api.sent, ['Hello']);
    expect(busy, [true, false]);
  });

  testWidgets('leaving in the middle keeps the text for the next visit', (
    tester,
  ) async {
    final gate = api.gate = Completer<void>();
    await pump(tester);
    await typeAndSend(tester, 'On its way');
    await leave(tester);
    gate.completeError(ApiException('gone'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await pump(tester);
    expect(composer(tester).text, 'On its way');
  });

  testWidgets(
    'a long chat opens at the last question; a change can be undone',
    (tester) async {
      final undos = <String>[];
      await pump(
        tester,
        undo: (id) async => undos.add(id),
        messages: [
          for (var i = 0; i < 20; i++) ...[
            chat('user', 'Question $i'),
            chat(
              'assistant',
              'Answer $i',
              changes: [PrdWrite(id: 'w$i', section: 'goals')],
            ),
          ],
        ],
      );
      expect(find.text('Question 19'), findsOneWidget);
      expect(find.text('Question 18'), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(undos, ['w19']);
    },
  );
}
