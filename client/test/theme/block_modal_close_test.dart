import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/theme/block_button.dart';
import 'package:insideout/theme/block_field.dart';
import 'package:insideout/theme/block_form.dart';
import 'package:insideout/theme/block_modal.dart';

import '_block_test_helpers.dart';

// A second click after a dialog closed used to close the page beneath it too
// and leave the app white until a reload.
void main() {
  var beneath = 0;

  Future<void> open(
    WidgetTester tester,
    void Function(BuildContext) show,
  ) async {
    beneath = 0;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => beneath++,
            child: Center(
              child: BlockButton(label: 'Open', onPressed: () => show(context)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  for (final gap in const [0, 16, 80, 140]) {
    testWidgets('a double click $gap ms apart leaves the page', (tester) async {
      await open(
        tester,
        (c) => showBlockConfirm(context: c, title: 'Sure?', message: 'Really.'),
      );
      final at = tester.getCenter(find.text('Confirm'));
      await tester.tapAt(at);
      if (gap > 0) await tester.pump();
      if (gap > 0) await tester.pump(Duration(milliseconds: gap));
      await tester.tapAt(at);
      await tester.pumpAndSettle();

      expect(find.text('Sure?'), findsNothing);
      expect(find.text('Open'), findsOneWidget);
      expect(beneath, 0);

      await tester.tapAt(const Offset(5, 5));
      expect(beneath, 1, reason: 'the page works again afterwards');
    });
  }

  testWidgets('a double click beside the dialog leaves the page', (
    tester,
  ) async {
    await open(
      tester,
      (c) => showBlockConfirm(context: c, title: 'Sure?', message: 'Really.'),
    );
    await tester.tapAt(const Offset(5, 5));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    expect(beneath, 0);
  });

  testWidgets('Escape closes a dialog without a field', (tester) async {
    await open(
      tester,
      (c) => showBlockModal<void>(
        context: c,
        title: 'Details',
        body: const Text('Only text'),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Only text'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('a refused write keeps the form and what was typed', (
    tester,
  ) async {
    var writes = <Completer<void>>[];
    List<String>? result;
    await open(tester, (c) async {
      result = await showBlockForm(
        context: c,
        title: 'New item',
        confirmLabel: 'Create',
        fields: const [BlockFormField(label: 'Title', required: true)],
        onSubmit: (_) => (writes..add(Completer())).last.future,
        errorText: (e) => 'Refused: $e',
      );
    });
    // The field has the cursor: typing needs no click, and Enter confirms.
    tester.testTextInput.enterText('Ship it');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.tap(find.text('Create'), warnIfMissed: false);
    await tester.pump();
    expect(writes, hasLength(1), reason: 'busy: a second press sends nothing');

    writes.single.completeError('no');
    await tester.pumpAndSettle();
    expect(find.text('Refused: no'), findsOneWidget);
    expect(find.text('Ship it'), findsOneWidget);
    expect(result, isNull);

    await tester.tap(find.text('Create'));
    await tester.pump();
    writes.last.complete();
    await tester.pumpAndSettle();
    expect(result, ['Ship it']);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('a screen reader pressing twice leaves the page', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(
      tester,
      (c) => showBlockConfirm(context: c, title: 'Sure?', message: 'Really.'),
    );
    final button = tester.getSemantics(find.text('Cancel'));
    expect(button.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    final id = button.id;
    final owner = tester.binding.renderViews.single.owner!.semanticsOwner!;
    owner.performAction(id, SemanticsAction.tap);
    owner.performAction(id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('after a refused Enter the field still has the cursor', (
    tester,
  ) async {
    await open(
      tester,
      (c) => showBlockForm(
        context: c,
        title: 'New item',
        confirmLabel: 'Create',
        fields: const [BlockFormField(label: 'Title', required: true)],
      ),
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('This field is required'), findsOneWidget);
    tester.testTextInput.enterText('Ship it');
    await tester.pump();
    expect(find.text('Ship it'), findsOneWidget);
  });

  testWidgets('changed text asks before it is lost, unchanged does not', (
    tester,
  ) async {
    void form(BuildContext c) => showBlockForm(
      context: c,
      title: 'Edit',
      confirmLabel: 'Save',
      fields: const [BlockFormField(label: 'Title', initial: 'Old')],
    );
    await open(tester, form);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing);

    await open(tester, form);
    tester.testTextInput.enterText('New');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.text('New'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('a field that asks for the cursor gets it', (tester) async {
    await open(
      tester,
      (c) => showBlockModal<void>(
        context: c,
        title: 'Password',
        body: const BlockField(label: 'Password', autofocus: true),
      ),
    );
    expect(tester.testTextInput.hasAnyClients, isTrue);
  });

  testWidgets('a lone button in a dialog is one for a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(
      tester,
      (c) => showBlockModal<void>(
        context: c,
        title: 'Details',
        body: const Text('Only text'),
        footer: [BlockButton(label: 'Edit', onPressed: () {})],
      ),
    );
    for (final name in const ['Edit', 'Close']) {
      expect(find.bySemanticsLabel(name), findsOneWidget);
    }
    semantics.dispose();
  });
}
