import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';

import '_prd_page_helpers.dart';

// What the page records, sends on or decides is the text on the screen, and the
// person can see whether that text is saved.
void main() {
  late ChatsApi api;
  setUp(() {
    api = ChatsApi([chat('a', 'Alpha')])
      ..author = 'u-me'
      ..sections = {for (final key in prdSectionKeys) key: 'old $key'};
  });

  Future<void> open(WidgetTester tester, {Size? size}) => pumpPrdPage(
    tester,
    api,
    openCoach: false,
    size: size ?? const Size(1400, 900),
  );

  Future<void> edit(WidgetTester tester, String was, String text) async {
    await tester.tap(find.text(was));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, was), text);
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await settle(tester);
  }

  Future<void> snapshot(WidgetTester tester) async {
    await tapTip(tester, 'More');
    await tap(tester, 'Save a version snapshot');
  }

  for (final size in const [Size(1400, 900), Size(420, 800)]) {
    testWidgets(
      'unsaved text is marked and Save stays in view at ${size.width}',
      (tester) async {
        await open(tester, size: size);
        expect(find.text('Unsaved changes'), findsNothing);
        await tester.ensureVisible(find.text('old goals'));
        await edit(tester, 'old goals', 'mine');
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -3000),
        );
        await settle(tester);
        expect(find.text('Unsaved changes'), findsOneWidget);

        api.gates['updatePrd'] = Completer();
        final save = tester.getCenter(find.text('Save'));
        await tester.tapAt(save);
        await tester.tapAt(save);
        await settle(tester);
        expect(find.text('Saving…'), findsOneWidget);
        api.gates['updatePrd']!.complete();
        await settle(tester);
        expect(find.text('Saved'), findsOneWidget);
        expect(find.text('Save'), findsNothing);
        expect(api.saves, hasLength(1));
        await edit(tester, 'old risks', 'more');
        expect(find.text('Unsaved changes'), findsOneWidget);
      },
    );
  }

  for (final key in [LogicalKeyboardKey.control, LogicalKeyboardKey.meta]) {
    testWidgets('${key.keyLabel}+S saves from inside a section', (
      tester,
    ) async {
      await open(tester);
      await edit(tester, 'old background', 'mine');
      await tester.sendKeyDownEvent(key);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(key);
      await settle(tester);
      expect(api.sections['background'], 'mine');
      expect(find.text('Saved'), findsOneWidget);
    });
  }

  testWidgets('a snapshot holds what is on the screen, and says it is saved', (
    tester,
  ) async {
    await open(tester);
    await edit(tester, 'old background', 'mine');
    await snapshot(tester);
    expect(api.sections['background'], 'mine');
    api.calls.clear();
    api.fails['snapshot v2'] = ApiException('down', status: 500);
    await tester.enterText(find.byType(TextField).last, 'v2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.textContaining('Server hiccup'), findsOneWidget);
    expect(find.text('v2'), findsOneWidget, reason: 'the note is kept');
    api.fails.clear();
    await tap(tester, 'Save');
    expect(find.text('Version saved'), findsOneWidget);
    expect(api.calls.last, 'getPrd', reason: 'the page shows the new version');
  });

  testWidgets('review gets what is on the screen, and can be taken back', (
    tester,
  ) async {
    await open(tester);
    await edit(tester, 'old background', 'mine');
    await tap(tester, 'Next: Request review');
    expect(
      api.calls.indexOf('updatePrd'),
      inInclusiveRange(0, api.calls.indexOf('status reviewing') - 1),
    );
    expect(find.textContaining('a workspace admin approves'), findsOneWidget);
    await tap(tester, 'Back to draft');
    expect(api.status, 'draft');
  });

  testWidgets('nothing is sent on while an edit waits for a choice', (
    tester,
  ) async {
    api.status = 'approved';
    await open(tester);
    await edit(tester, 'old background', 'mine');
    api.write({'background': 'theirs'});
    await tap(tester, 'Draft the roadmap');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await settle(tester);
    await snapshot(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await settle(tester);
    await tap(tester, 'Request review');
    expect(find.text('Optional note'), findsNothing);
    expect(api.calls.where((c) => c.startsWith('build')), isEmpty);
    expect(api.status, 'approved');
    expect(api.sections['background'], 'theirs');
    expect(find.text('Draft the roadmap'), findsOneWidget);
  });

  testWidgets('empty sections are named before a review', (tester) async {
    api.write({'risks': ' ', 'users': ''});
    await open(tester);
    await tap(tester, 'Next: Request review');
    expect(find.textContaining('• Target Users & Personas'), findsOneWidget);
    expect(find.textContaining('• Risks & Open Questions'), findsOneWidget);
    expect(find.textContaining('• Goals'), findsNothing);
    await tap(tester, 'Cancel');
    expect(api.status, 'draft');
    await tap(tester, 'Next: Request review');
    await tester.tap(find.text('Request review').last);
    await settle(tester);
    expect(api.status, 'reviewing');
  });

  testWidgets('a new review of an approved PRD asks first', (tester) async {
    api.status = 'approved';
    await open(tester);
    await tap(tester, 'Request review');
    expect(find.textContaining('not approved again until'), findsOneWidget);
    expect(api.status, 'approved');
    await tester.tap(find.text('Request review').last);
    await settle(tester);
    expect(api.status, 'reviewing');
  });

  testWidgets('a text over the limit is named, and the others are saved', (
    tester,
  ) async {
    await open(tester);
    await edit(tester, 'old users', 'mine');
    await edit(tester, 'old background', 'x' * 10007);
    await tap(tester, 'Save');
    expect(
      find.textContaining(
        '“Background & Problem Statement” is too long, 10007 of 10000',
      ),
      findsOneWidget,
    );
    expect(api.saves.single.sections, {'users': 'mine'});
  });

  testWidgets('an empty title is named, and the sections are saved', (
    tester,
  ) async {
    await open(tester);
    await edit(tester, 'old users', 'mine');
    await tester.enterText(find.byType(TextField).first, ' ');
    await tester.pump();
    await tap(tester, 'Save');
    expect(find.textContaining('give this PRD a title'), findsOneWidget);
    expect(api.saves.single.sections, {'users': 'mine'});
    expect(api.saves.single.title, isNull);
  });

  testWidgets('drafting the roadmap shows it works and runs once', (
    tester,
  ) async {
    api.status = 'approved';
    api.gates['build en-US'] = Completer();
    await open(tester);
    final at = tester.getCenter(find.text('Draft the roadmap'));
    await tester.tapAt(at);
    await tester.tapAt(at);
    await settle(tester);
    expect(find.text('Drafting…'), findsOneWidget);
    await tester.tapAt(at);
    api.gates['build en-US']!.complete();
    await settle(tester);
    expect(find.text('The plan'), findsOneWidget);
    await tap(tester, 'Cancel');
    expect(find.text('The plan'), findsNothing);
    expect(api.calls.where((c) => c.startsWith('build')), hasLength(1));
  });

  testWidgets('the roadmap button says when, and is not for a reader', (
    tester,
  ) async {
    await open(tester);
    expect(find.textContaining('once this PRD is approved'), findsOneWidget);
    api
      ..author = 'u-author'
      ..role = 'member'
      ..access = 'view'
      ..status = 'approved';
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.text('Draft the roadmap'), findsNothing);
  });

  testWidgets('a long title wraps, and the accent is short', (tester) async {
    api.title = 'Loyalty stamps for regulars who come back every week';
    await open(tester, size: const Size(420, 800));
    final title = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(title.maxLines, isNull);
    expect(
      tester.getSize(find.byType(TextField).first).height,
      greaterThan(title.style.fontSize! * 2),
    );
    final accent = find.byWidgetPredicate(
      (w) => w is Container && w.constraints?.maxWidth == 40,
    );
    expect(tester.getSize(accent).width, 40);
    // Enter saves instead of breaking the title.
    await tester.enterText(find.byType(TextField).first, 'One\ntwo');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(api.saves.single.title, 'Onetwo');
  });

  testWidgets('a click in a long section puts the cursor there', (
    tester,
  ) async {
    final text = [
      for (var i = 1; i <= 40; i++) 'Paragraph number $i says **bold** things.',
    ].join('\n\n');
    api.write({'background': text});
    await open(tester);
    final third = find.textContaining('number 3 says');
    final before = tester.getTopLeft(third).dy;
    await tester.tapAt(tester.getTopLeft(third) + const Offset(150, 8));
    await settle(tester);
    final field = tester.widget<TextField>(
      find.widgetWithText(TextField, text),
    );
    final start = text.indexOf('Paragraph number 3');
    expect(
      field.controller!.selection.baseOffset,
      inInclusiveRange(start, start + 41),
    );
    final caret = tester
        .state<EditableTextState>(
          find.descendant(
            of: find.byWidget(field),
            matching: find.byType(EditableText),
          ),
        )
        .renderEditable;
    final at = caret.localToGlobal(
      caret.getLocalRectForCaret(field.controller!.selection.extent).topLeft,
    );
    expect((at.dy - before).abs(), lessThan(200));
  });
}
