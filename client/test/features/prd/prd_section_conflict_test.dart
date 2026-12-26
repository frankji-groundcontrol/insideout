import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/features/prd/prd_editors.dart';
import 'package:insideout/features/prd/prd_section_conflict.dart';

import '_prd_page_helpers.dart';

// The person and the coach write in the same PRD: neither loses text unasked.
void main() {
  late ChatsApi api;
  setUp(() {
    api = ChatsApi([chat('a', 'Alpha')])
      ..sections = {'background': 'old b', 'users': 'old u'};
  });

  const notice =
      'This text changed while you were editing. Yours is not saved until you choose.';

  /// The box of a section, found by its text; opened for editing.
  Future<void> edit(WidgetTester tester, String was, String text) async {
    await tester.tap(find.text(was));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, was), text);
    await settle(tester);
  }

  /// Types in the background section while the coach rewrites it.
  Future<void> collide(WidgetTester tester) async {
    await pumpPrdPage(tester, api);
    await edit(tester, 'old b', 'mine');
    api.write({'background': 'theirs'});
    await coach(tester).onPrdUpdated();
    await settle(tester);
  }

  Future<void> tapIn(WidgetTester tester, String label) async {
    // Clear of the dock at the foot of the page.
    await Scrollable.ensureVisible(
      tester.element(find.text(label)),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(find.text(label));
    await settle(tester);
  }

  testWidgets('both versions show; Use takes the other one', (tester) async {
    await collide(tester);
    expect(find.text(notice), findsOneWidget);
    expect(find.text('theirs'), findsOneWidget);
    expect(find.text('mine'), findsOneWidget);
    await tapIn(tester, 'Use the other version');
    expect(find.byType(PrdSectionConflict), findsNothing);
    expect(find.text('mine'), findsNothing);
    expect(find.text('theirs'), findsOneWidget);
    expect(await coach(tester).onBeforeSend!(), isTrue);
    expect(api.saves, isEmpty);
  });

  testWidgets('Keep hides the notice, and the next save sends mine', (
    tester,
  ) async {
    await collide(tester);
    await tapIn(tester, 'Keep mine');
    expect(find.byType(PrdSectionConflict), findsNothing);
    expect(await coach(tester).onBeforeSend!(), isTrue);
    expect(api.saves.single.sections, {'background': 'mine'});
  });

  // aut2: the notice can be screens away, so a second Save used to replace text
  // the person had never seen. Only "Keep mine" does that now.
  testWidgets('Save never replaces the other version by itself', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    await edit(tester, 'old b', 'mine');
    await edit(tester, 'old u', 'my users');
    api.write({'background': 'theirs'}); // from another tab
    for (var i = 0; i < 2; i++) {
      await tapIn(tester, 'Save');
      expect(api.sections, {'background': 'theirs', 'users': 'my users'});
      expect(find.text(notice), findsOneWidget);
      expect(find.text('mine'), findsOneWidget);
      expect(find.text('Unsaved changes'), findsOneWidget);
    }
    expect(api.saves, hasLength(1));

    await tapIn(tester, 'Keep mine');
    await tapIn(tester, 'Save');
    expect(api.sections['background'], 'mine');
    expect(api.saves.last.title, isNull);
    expect(find.text('Saved'), findsOneWidget);
  });

  testWidgets('a save that leaves a section out says which and goes there', (
    tester,
  ) async {
    api.sections = {
      for (final key in ['background', 'requirements']) key: 'long\n\n' * 60,
      'risks': 'old r',
    };
    await pumpPrdPage(tester, api, openCoach: false);
    await tester.ensureVisible(find.text('old r'));
    await edit(tester, 'old r', 'mine');
    api.write({'risks': 'theirs'});
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 20000));
    await settle(tester);

    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(
      find.textContaining('“Risks & Open Questions” was changed meanwhile'),
      findsOneWidget,
    );
    expect(tester.getRect(find.text(notice)).top, inInclusiveRange(0, 700));
    expect(api.saves, isEmpty);
  });

  testWidgets('two people rename the PRD: the second is asked', (tester) async {
    await pumpPrdPage(tester, api, openCoach: false);
    final title = find.byType(TextField).first;
    await tester.enterText(title, 'My title');
    api.title = 'Their title';
    api.write({});
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(api.saves, isEmpty);
    expect(find.text('Their title'), findsOneWidget);
    await tapIn(tester, 'Keep mine');
    await tapIn(tester, 'Save');
    expect(api.saves.single.title, 'My title');
  });

  testWidgets('before a message only the settled edits are saved', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    api.calls.clear();
    expect(await coach(tester).onBeforeSend!(), isTrue);
    expect(api.calls, isEmpty, reason: 'nothing was edited');

    await tester.enterText(find.byType(TextField).first, 'New title');
    await edit(tester, 'old b', 'mine');
    await edit(tester, 'old u', 'my users');
    // The coach's change was not seen here yet.
    api.write({'background': 'theirs'});
    expect(await coach(tester).onBeforeSend!(), isTrue);
    await settle(tester);
    expect(api.saves.single.title, isNull);
    expect(api.saves.single.sections, {'users': 'my users'});
    expect(find.text(notice), findsOneWidget);
    expect(find.text('New title'), findsOneWidget);
    expect(api.sections['background'], 'theirs');
  });

  testWidgets('a failed save before a message says so and answers false', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    await edit(tester, 'old b', 'mine');
    api.fails['updatePrd'] = ApiException('down', status: 500);
    expect(await coach(tester).onBeforeSend!(), isFalse);
    await settle(tester);
    expect(find.textContaining('Save failed'), findsOneWidget);
    expect(find.text('mine'), findsOneWidget);
  });

  testWidgets('text typed while the save runs is kept and is no conflict', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    await edit(tester, 'old b', 'mine');
    api.gates['updatePrd'] = Completer();
    final saved = coach(tester).onBeforeSend!();
    await settle(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'mine'),
      'mine, more',
    );
    api.gates['updatePrd']!.complete();
    expect(await saved, isTrue);
    await settle(tester);
    expect(find.text('mine, more'), findsOneWidget);
    expect(find.byType(PrdSectionConflict), findsNothing);
  });

  testWidgets('an undo under unsaved edits shows both versions', (
    tester,
  ) async {
    api.sections = {'background': 'by the coach'};
    await pumpPrdPage(tester, api);
    await edit(tester, 'by the coach', 'by the coach and me');
    await coach(tester).onUndoWrite!('w1');
    await settle(tester);
    expect(find.text(notice), findsOneWidget);
    expect(find.text('before the coach'), findsOneWidget);
    expect(find.text('by the coach and me'), findsOneWidget);
  });

  test('a conflict ends when the two versions agree', () {
    final e = PrdEditors();
    void stored(int minute, String goals) =>
        e.show(prdAt(minute, {'goals': goals}));
    stored(0, 'old');
    e.sections['goals']!.text = 'mine';
    stored(1, 'other');
    expect(e.conflicts, {'goals': 'other'});
    stored(2, 'other');
    expect(e.conflicts, {
      'goals': 'other',
    }, reason: 'a re-read settles nothing');
    stored(3, 'mine');
    expect(e.conflicts, isEmpty);
    e.dispose();
  });
}
