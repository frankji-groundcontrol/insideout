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
      'This section changed while you were editing. Saving keeps your text.';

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

  testWidgets('Save keeps mine and settles it, without the title', (
    tester,
  ) async {
    await collide(tester);
    await tapIn(tester, 'Save');
    expect(api.saves.single.title, isNull);
    expect(api.saves.single.sections, {'background': 'mine'});
    expect(find.byType(PrdSectionConflict), findsNothing);
    await tapIn(tester, 'Save');
    expect(api.saves, hasLength(1), reason: 'nothing is left to save');
  });

  testWidgets('Save does not replace a change this page has not shown', (
    tester,
  ) async {
    await pumpPrdPage(tester, api);
    await edit(tester, 'old b', 'mine');
    await edit(tester, 'old u', 'my users');
    api.write({'background': 'theirs'}); // from another tab
    await tapIn(tester, 'Save');
    expect(api.sections, {'background': 'theirs', 'users': 'my users'});
    expect(find.text(notice), findsOneWidget);
    expect(find.text('mine'), findsOneWidget);
    await tapIn(tester, 'Save'); // now they know
    expect(api.sections['background'], 'mine');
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
