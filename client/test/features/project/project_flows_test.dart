import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '_project_flows_helpers.dart';

// Pins the Evidence page's write flows (edit / delete project, post / edit /
// remove an update, repo save + sync) end to end against a recording fake, so
// restructuring the page cannot silently drop a verb, an argument, or a reload.
void main() {
  testWidgets('edit project writes the trimmed title, description and status', (
    tester,
  ) async {
    final api = await pumpFlows(tester);
    expect(api.loads, 1);

    await tester.tap(find.text('Edit project'));
    await tester.pumpAndSettle();
    final fields = inDialog(find.byType(TextField));
    await tester.enterText(fields.at(0), '  Renamed  ');
    await tester.enterText(fields.at(1), 'new desc');
    await tester.tap(inDialog(find.byType(DropdownButton<String>)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paused').last);
    await tester.pumpAndSettle();
    await tester.tap(inDialog(find.text('Save')));
    await tester.pumpAndSettle();

    // The owner did not change, so it is not sent (rv5-PARB-08).
    expect(api.calls, ['updateProject:p1:Renamed:new desc:paused:null']);
    expect(api.loads, 2, reason: 'a saved edit reloads the page');
  });

  testWidgets('cancelling the edit writes nothing', (tester) async {
    final api = await pumpFlows(tester);
    await tester.tap(find.text('Edit project'));
    await tester.pumpAndSettle();
    await tester.tap(inDialog(find.text('Cancel')));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(api.loads, 1);
  });

  testWidgets(
    'delete project confirms, deletes, then leaves for the workspace',
    (tester) async {
      final api = await pumpFlows(tester);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Delete “Flows” with its 2 tasks and all evidence and updates? '
          'You cannot undo this.',
        ),
        findsOneWidget,
      );
      await tester.tap(inDialog(find.text('Delete')).last);
      await tester.pumpAndSettle();

      expect(api.calls, ['deleteProject:p1']);
      expect(find.text('workspace ws1'), findsOneWidget);
    },
  );

  testWidgets('a failed delete says that nothing was deleted', (tester) async {
    final api = await pumpFlows(tester)
      ..offline = true;
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(inDialog(find.text('Delete')).last);
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(find.textContaining('Not deleted — '), findsOneWidget);
  });

  testWidgets('a write that finds the project gone shows the closed page', (
    tester,
  ) async {
    final api = await pumpFlows(tester)
      ..closed = true;
    await tester.tap(find.text('Post an update'));
    await tester.pumpAndSettle();
    await tester.enterText(inDialog(find.byType(TextField)), 'hello');
    await tester.tap(inDialog(find.text('Post')));
    await tester.pumpAndSettle();
    expect(find.text('hello'), findsOneWidget, reason: 'kept to copy');
    await tester.tap(inDialog(find.text('Cancel')));
    await tester.pumpAndSettle();
    expect(find.text('You cannot open this page'), findsOneWidget);
    expect(find.text('Post an update'), findsNothing);
    expect(api.calls, isEmpty);
  });

  testWidgets('post an update sends the kind and the trimmed text', (
    tester,
  ) async {
    final api = await pumpFlows(tester);
    await tester.tap(find.text('Post an update'));
    await tester.pumpAndSettle();
    await tester.tap(inDialog(find.byType(DropdownButton<String>)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blocker').last);
    await tester.pumpAndSettle();
    await tester.enterText(inDialog(find.byType(TextField)), '  stuck  ');
    await tester.tap(inDialog(find.text('Post')));
    await tester.pumpAndSettle();

    expect(api.calls, ['addUpdate:p1:blocker:stuck']);
    expect(api.loads, 2);
  });

  testWidgets('a post that fails keeps the dialog, the text and says why', (
    tester,
  ) async {
    final api = await pumpFlows(tester)
      ..offline = true;
    await tester.tap(find.text('Post an update'));
    await tester.pumpAndSettle();
    await tester.enterText(inDialog(find.byType(TextField)), 'long text');
    await tester.tap(inDialog(find.text('Post')));
    await tester.pumpAndSettle();
    expect(inDialog(find.text('long text')), findsOneWidget);
    expect(inDialog(find.text('Server hiccup — try again')), findsOneWidget);

    api.offline = false;
    await tester.tap(inDialog(find.text('Post')));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(api.calls, ['addUpdate:p1:note:long text']);
  });

  testWidgets('a member has no menu on what someone else wrote', (
    tester,
  ) async {
    await pumpFlows(tester, me: 'mia');
    expect(find.text('shipped the flow'), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsNothing);
  });

  testWidgets('an update says who wrote it, below the button to post one', (
    tester,
  ) async {
    await pumpFlows(tester);
    expect(find.textContaining('Olive · '), findsOneWidget);
    expect(find.text('old desc'), findsOneWidget, reason: 'the description');
    expect(
      tester.getCenter(find.text('Post an update')).dy,
      lessThan(tester.getTopLeft(find.text('shipped the flow')).dy),
    );
  });

  testWidgets('an empty update is not posted', (tester) async {
    final api = await pumpFlows(tester);
    await tester.tap(find.text('Post an update'));
    await tester.pumpAndSettle();
    await tester.tap(inDialog(find.text('Post')));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(api.loads, 1);
  });

  testWidgets('a note can be edited and removed from its menu', (tester) async {
    final api = await pumpFlows(tester);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();
    await tester.enterText(inDialog(find.byType(TextField)), 'shipped it');
    await tester.tap(inDialog(find.text('Save')));
    await tester.pumpAndSettle();
    expect(api.calls, ['editUpdate:up1:shipped it']);
    expect(api.loads, 2);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    // There is no undo, so it asks first (pro23).
    expect(api.calls, ['editUpdate:up1:shipped it']);
    await tester.tap(inDialog(find.text('Delete')));
    await tester.pumpAndSettle();
    expect(api.calls, ['editUpdate:up1:shipped it', 'removeUpdate:up1']);
    expect(api.loads, 3);
  });

  testWidgets('repo save and sync go through the GitHub card', (tester) async {
    final api = await pumpFlows(tester);

    await tester.enterText(find.byType(TextField), '  owner/repo  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.calls, ['setRepo:p1:owner/repo']);
    expect(api.loads, 2);
    expect(find.text('Repository saved'), findsOneWidget);

    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'syncGithub:p1');
    expect(find.text('Synced — 3 new commit(s) added.'), findsOneWidget);
  });

  testWidgets('the roadmap button opens this project\'s roadmap', (
    tester,
  ) async {
    await pumpFlows(tester);
    await tester.tap(find.text('Roadmap').first);
    await tester.pumpAndSettle();
    expect(find.text('roadmap p1'), findsOneWidget);
  });
}
