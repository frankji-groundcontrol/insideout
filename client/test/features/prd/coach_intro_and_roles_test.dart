import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/coach_agent_transcript.dart';
import 'package:insideout/features/prd/coach_chat.dart';
import 'package:insideout/features/prd/coach_pictures.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

import 'coach_agent_harness.dart' show FakeApi, chat;

Future<void> _pump(
  WidgetTester tester,
  List<ChatMessage> messages, {
  bool busy = false,
  bool hasIdea = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(600, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final pictures = CoachPictures(PictureShelf(FakeApi(), 'c1'));
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) =>
          Appearance(store: MemorySettingsStore(), locale: 'en-US', dark: true),
      child: MaterialApp(
        theme: cobaltTheme(Cobalt.dark, brightness: Brightness.dark),
        home: Scaffold(
          body: CoachAgentTranscript(
            messages: messages,
            busy: busy,
            hasIdea: hasIdea,
            pictures: pictures,
            seesImages: false,
            onPick: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('intro hides while waiting for the first reply', (tester) async {
    await _pump(tester, const []);
    expect(find.byType(CoachIntro), findsOneWidget);
    expect(find.text('COACH'), findsOneWidget);

    await _pump(tester, [chat('user', 'Track team work')], busy: true);
    expect(find.byType(CoachIntro), findsNothing);
    expect(find.text('Track team work'), findsOneWidget);
    expect(find.text('YOU'), findsOneWidget);

    // A chat opened with a seeded idea and no turn in flight still offers the
    // framed COACH starter card.
    await _pump(tester, [chat('user', 'Track team work')], busy: false);
    expect(find.byType(CoachIntro), findsOneWidget);
    expect(find.text('COACH'), findsOneWidget);

    await _pump(tester, const [], hasIdea: true); // a title only
    expect(find.text('Start from my idea'), findsOneWidget);
  });

  testWidgets('user messages align right and coach replies align left', (
    tester,
  ) async {
    await _pump(tester, [
      chat('user', 'Track team work'),
      chat('assistant', 'Who uses this?'),
    ]);

    final userRight = tester.getTopRight(find.text('YOU')).dx;
    final coachLeft = tester.getTopLeft(find.text('COACH')).dx;
    expect(userRight, greaterThan(coachLeft + 200));
  });
}
