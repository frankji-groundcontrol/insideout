import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/coach_composer.dart';
import 'package:insideout/features/prd/coach_picture.dart';
import 'package:insideout/session/appearance.dart';

import 'coach_agent_harness.dart';

Map<String, Object?> _image(int n) => {
  'id': 'i$n',
  'width': 160,
  'height': 120,
};

ChatMessage _withPicture(String content) => ChatMessage(
  id: 'm1',
  role: 'user',
  content: content,
  images: [MessageImage.fromJson(_image(1))],
);

const _refused = {'type': 'failed', 'status': 500, 'undone': true};

Finder _ready(int n) => find.bySemanticsLabel('Picture $n, ready to send');

void main() {
  testWidgets('a picture uploads, waits for it, and goes with the text', (
    tester,
  ) async {
    final page = AgentPage();
    await page.open(tester);
    await tester.tap(find.byTooltip('Add a picture'));
    expect(page.pictures.picks, 1);

    page.api.gate = Completer();
    page.pictures.onPictures([() async => onePixel]);
    await tester.pump();
    await tester.pump();
    expect(find.bySemanticsLabel('Picture 1, uploading'), findsOneWidget);
    expect(sendAllowed(tester), isFalse);
    page.api.gate!.complete();
    await tester.pumpAndSettle();
    expect(_ready(1), findsOneWidget);

    await typeAndSend(tester, 'What is this?');
    expect(page.worker.sent.last, {
      'type': 'prompt',
      'text': 'What is this?',
      'images': [_image(1)],
    });
    expect(_ready(1), findsNothing);
    expect(find.byType(CoachPicture), findsOneWidget);
    expect(find.bySemanticsLabel('Picture you sent'), findsOneWidget);
    expect(page.api.loads, isEmpty, reason: 'it is still in memory');
    await leave(tester);
    expect(page.pictures.closed, isTrue);
  });

  testWidgets('a picture needs no text; nothing at all is not sent', (
    tester,
  ) async {
    final page = AgentPage();
    await page.open(tester);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(page.worker.prompts, isEmpty);
    await page.attach(tester);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(page.worker.sent.last, containsPair('text', ''));
    expect(page.worker.sent.last, containsPair('images', [_image(1)]));
    expect(find.byType(CoachPicture), findsOneWidget);
  });

  testWidgets('a suggestion leaves the attached picture alone', (tester) async {
    final page = AgentPage();
    await page.open(tester);
    await page.attach(tester);
    final l10n = Appearance(store: MemorySettingsStore(), locale: 'en-US');
    final suggestion = l10n.suggestions('clarify').first;
    await tester.tap(find.text(suggestion));
    await tester.pumpAndSettle();
    expect(page.worker.sent.last, {'type': 'prompt', 'text': suggestion});
    expect(_ready(1), findsOneWidget);
  });

  testWidgets('a removed picture is not sent', (tester) async {
    final page = AgentPage();
    await page.open(tester);
    await page.attach(tester, 2);
    await tester.tap(find.byTooltip('Remove picture 1'));
    await tester.pumpAndSettle();
    await typeAndSend(tester, 'One');
    expect(page.worker.sent.last, containsPair('images', [_image(2)]));
  });

  testWidgets('a refusal gives text and pictures back, before newer ones', (
    tester,
  ) async {
    final page = AgentPage();
    await page.open(tester);
    await page.attach(tester, 3);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    await page.attach(tester, 2);
    await tester.enterText(find.byType(TextField), 'typed since');
    await page.say(tester, [_refused]);
    expect(find.byType(CoachPicture), findsNothing);
    expect(composer(tester).text, 'typed since');
    expect(_ready(5), findsOneWidget);
    expect(find.text('A message can carry 4 pictures.'), findsOneWidget);
    expect(sendAllowed(tester), isFalse);
    await tester.tap(find.byTooltip('Remove picture 5'));
    await tester.pumpAndSettle();
    expect(find.text('A message can carry 4 pictures.'), findsNothing);
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(
      page.worker.sent.last,
      containsPair('images', [for (var n = 1; n < 5; n++) _image(n)]),
    );
  });

  testWidgets('after a crash only a picture that was not stored returns', (
    tester,
  ) async {
    for (final stored in [true, false]) {
      final page = AgentPage(shown: [chat('user', '')]);
      await page.open(tester);
      await page.attach(tester);
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
      page.stored = [chat('user', ''), if (stored) _withPicture('')];
      page.worker.breakDown();
      await tester.pumpAndSettle();
      expect(_ready(1), stored ? findsNothing : findsOneWidget);
      await leave(tester);
    }
  });

  testWidgets('says why a picture was not taken', (tester) async {
    final page = AgentPage();
    await page.open(tester);
    Future<void> refused(String code, String words) async {
      page.api.refusal = ApiException('x', status: 409, code: code);
      await page.attach(tester);
      expect(find.text(words), findsOneWidget);
      expect(find.byTooltip('Remove picture 1'), findsNothing);
    }

    await refused(
      'picture_unreadable',
      'This file is not a picture I can open.',
    );
    await refused('picture_too_big', 'This picture is too big.');
    await refused(
      'picture_quota',
      'You have used all the space for pictures. '
          'Delete an old chat to free some.',
    );
    page.api.refusal = null;
    await page.attach(tester, 5);
    expect(find.text('A message can carry 4 pictures.'), findsOneWidget);
    expect(_ready(4), findsOneWidget);
    expect(sendAllowed(tester), isTrue, reason: 'the first four are fine');
  });

  testWidgets('a coach that cannot see says so before sending', (tester) async {
    for (final sees in [true, false]) {
      final page = AgentPage(seesImages: sees);
      await page.open(tester);
      final notice = find.textContaining('cannot look at pictures here');
      expect(notice, findsNothing);
      await page.attach(tester);
      expect(notice, sees ? findsNothing : findsOneWidget);
      expect(sendAllowed(tester), isTrue);
      await leave(tester);
    }
  });

  testWidgets('no button where no picture can be chosen', (tester) async {
    await AgentPage(attaches: false).open(tester);
    expect(find.byType(CoachComposer), findsOneWidget);
    expect(find.byTooltip('Add a picture'), findsNothing);
  });

  testWidgets('a stored picture opens on a tap; a failed one loads again', (
    tester,
  ) async {
    final page = AgentPage(shown: [_withPicture('Look')]);
    page.api.refusal = ApiException('gone', status: 404);
    await page.open(tester);
    expect(page.api.loads, ['i1']);
    await tester.enterText(find.byType(TextField), 'a repaint');
    await tester.pumpAndSettle();
    expect(page.api.loads, ['i1'], reason: 'it does not ask by itself');

    page.api.refusal = null;
    await tester.tap(find.byType(CoachPicture));
    await tester.pumpAndSettle();
    expect(page.api.loads, ['i1', 'i1']);
    await tester.tap(find.byType(CoachPicture));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('takes a drop on the coach alone, and a paste while in use', (
    tester,
  ) async {
    final page = AgentPage();
    await page.open(tester);
    final accepts = page.pictures.accepts;
    expect(accepts(const Offset(350, 100)), isTrue);
    expect(accepts(const Offset(900, 100)), isFalse, reason: 'beside it');
    expect(accepts(), isTrue);
    unawaited(
      showDialog<void>(
        context: tester.element(find.byType(CoachComposer)),
        builder: (_) => const AlertDialog(content: TextField()),
      ),
    );
    await tester.pumpAndSettle();
    expect(accepts(const Offset(350, 100)), isFalse, reason: 'behind a dialog');
    expect(accepts(), isFalse);
  });

  // What the window leaves of a 320 by 568 screen.
  testWidgets('fits a phone with the keyboard up, in both languages', (
    tester,
  ) async {
    for (final locale in ['en-US', 'zh-CN']) {
      final page = AgentPage(shown: [_withPicture('Look')], seesImages: false);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await page.open(tester, locale: locale, size: const Size(320, 460));
      await page.attach(tester, 5);
      await tester.enterText(find.byType(TextField), 'a\nb\nc\nd\ne');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(140));
      await leave(tester);
    }
  });
}
