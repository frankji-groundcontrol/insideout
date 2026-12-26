@TestOn('browser')
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/coach_message.dart';
import 'package:insideout/features/prd/coach_pictures.dart';
import 'package:insideout/features/prd/coach_transcript.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

// In a desktop browser every SelectionArea holds a view of the page. Flutter
// measures it one frame later, also when a fast scroll has removed it: with one
// for each message this scroll logged 52 errors. Now the chat has one.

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
  testWidgets(
    'a long chat scrolls fast without an error',
    (tester) async {
      await _pump(tester, [
        for (var i = 0; i < 400; i++)
          i.isEven
              ? ChatMessage(id: '$i', role: 'user', content: 'Question $i')
              : ChatMessage(
                  id: '$i',
                  role: 'assistant',
                  content:
                      'Answer $i\n\n${'word ' * (i * 7 % 200)}\n\n'
                      '| a | b |\n|---|---|\n| $i | x |',
                ),
      ]);
      for (var i = 0; i < 28; i++) {
        tester.binding.handlePointerEvent(
          PointerScrollEvent(
            position: const Offset(100, 200),
            scrollDelta: Offset(0, i < 14 ? -3000 : 3000),
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
        // The browser makes the views outside the test's own time.
        await tester.runAsync(() => Future.delayed(Durations.short1));
      }
      expect(find.byType(CoachMessage).evaluate().length, lessThan(40));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
}
