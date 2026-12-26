import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/coach_pictures.dart';
import 'package:insideout/features/prd/coach_transcript.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

final _api = ApiClient(
  baseUrl: 'http://127.0.0.1:9/api/v1',
  readAccess: () async => null,
  readRefresh: () async => null,
  writeTokens: (_, _) async {},
  clearTokens: () async {},
);

Future<void> _pump(WidgetTester tester, List<ChatMessage> messages) =>
    tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => Appearance(),
        child: MaterialApp(
          home: Material(
            child: CoachTranscript(
              messages: messages,
              busy: false,
              shelf: PictureShelf(_api, 'c'),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('text is selected over two messages and copied', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.setData'
          ? copied = (call.arguments as Map)['text'] as String
          : null,
    );
    await _pump(tester, [
      ChatMessage(id: '1', role: 'user', content: 'My question'),
      ChatMessage(id: '2', role: 'assistant', content: '# Head\n\nThe answer'),
    ]);
    await tester.pump(); // the texts report to the chat after a frame
    final mouse = await tester.startGesture(
      tester.getTopLeft(find.text('My question')) + const Offset(1, 5),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    final end = find.textContaining('The answer', findRichText: true);
    await mouse.moveTo(tester.getBottomRight(end.last) - const Offset(1, 2));
    await tester.pump();
    await mouse.up();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(
      copied,
      allOf(contains('My question'), contains('Head\nThe answer')),
    );
  });
}
