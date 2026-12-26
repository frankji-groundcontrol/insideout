import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/prd/coach_window.dart';
import 'package:insideout/theme/block_field.dart';
import 'package:provider/provider.dart';

import '_prd_page_helpers.dart';

class _LifeApi extends ChatsApi {
  _LifeApi() : super([]);

  @override
  Future<PrdContents> prdContents(String id) async {
    return const PrdContents(chats: 2, revisions: 1, tasks: 3);
  }

  @override
  Future<void> deletePrd(String id) async => calls.add('delete prd');

  var mayWrite = true;

  @override
  Future<List<Project>> listProjects(String workspaceId) async => [
    for (final (id, may) in [('mine', mayWrite), ('theirs', false)])
      Project.fromJson({
        'id': id,
        'workspaceId': workspaceId,
        'title': 'Project $id',
        'description': '',
        'status': 'active',
        'canWritePlan': may,
        'createdAt': '2026-01-01T00:00:00Z',
      }),
  ];

  @override
  Future<Prd> movePrd(String id, String? projectId) async {
    calls.add('move $projectId');
    write(const {});
    return getPrd(id);
  }
}

// What becomes of a PRD: an approval that ends with a change, a rejection that
// says why, a first word, a move and a delete.
void main() {
  late _LifeApi api;
  setUp(() {
    api = _LifeApi()
      ..sections = {for (final key in prdSectionKeys) key: 'old $key'};
  });

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label).last);
    await tester.tap(find.text(label).last);
    await settle(tester);
  }

  testWidgets('the save bar says that saving ends the approval', (
    tester,
  ) async {
    api.status = 'approved';
    await pumpPrdPage(
      tester,
      api,
      openCoach: false,
      size: const Size(390, 844),
    );
    expect(find.textContaining('ends the approval'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'New title');
    await settle(tester);
    expect(find.textContaining('ends the approval'), findsOneWidget);
    api.status = 'draft'; // as the server answers the save
    await tap(tester, 'Save');
    expect(find.text('Draft'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Newer title');
    await settle(tester);
    expect(find.text('Unsaved changes'), findsOneWidget);
  });

  testWidgets('a rejection needs a reason, and the page shows it', (
    tester,
  ) async {
    api.status = 'reviewing';
    await pumpPrdPage(tester, api, openCoach: false);
    await tap(tester, 'Reject');
    await tap(tester, 'Reject');
    expect(api.status, 'reviewing');
    await tester.enterText(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      ),
      'No numbers.',
    );
    await tap(tester, 'Reject');
    expect(api.status, 'rejected');
    expect(find.text('Rejected: No numbers.'), findsOneWidget);
  });

  testWidgets('an empty PRD starts with the coach until the first word', (
    tester,
  ) async {
    api
      ..sections = {}
      ..author = 'u-me'
      ..chats = [chat('c', 'Old chat')];
    await pumpPrdPage(tester, api, openCoach: false);
    expect(find.text('Next: Request review'), findsNothing);
    await tap(tester, 'Start with the coach');
    expect(find.byTooltip('Close the coach'), findsOneWidget);
    await tapTip(tester, 'Close the coach');
    await tester.enterText(find.byType(TextField).at(1), 'Why now');
    await settle(tester);
    expect(find.text('Start with the coach'), findsNothing);
    expect(find.text('Next: Request review'), findsOneWidget);
  });

  testWidgets('a move offers the projects one may write to', (tester) async {
    await pumpPrdPage(tester, api, openCoach: false);
    await tapTip(tester, 'More');
    await tap(tester, 'Move to a project…');
    final select = tester.widget<BlockSelect<String>>(
      find.byType(BlockSelect<String>),
    );
    expect(select.options.map((o) => o.value), ['', 'mine']);
    select.onChanged!('mine');
    await tap(tester, 'Move');
    expect(api.calls, contains('move mine'));
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('without another project to write to, a move says so', (
    tester,
  ) async {
    api.mayWrite = false;
    await pumpPrdPage(tester, api, openCoach: false);
    await tapTip(tester, 'More');
    await tap(tester, 'Move to a project…');
    expect(find.textContaining('no other project here'), findsOneWidget);
  });

  testWidgets('deleting names what goes, then leaves for the list', (
    tester,
  ) async {
    await pumpPrdPage(tester, api, openCoach: false);
    final focus = tester.element(find.byType(CoachWindow)).read<LoopFocus>();
    expect(focus.prdId, 'prd-1');
    // An unsaved edit asks nothing more: there is nothing left to save it in.
    await tester.enterText(find.byType(TextField).first, 'typed');
    await settle(tester);
    await tapTip(tester, 'More');
    await tap(tester, 'Delete PRD');
    expect(find.text('Delete “Ship a thing”?'), findsOneWidget);
    expect(
      find.textContaining(
        '• 2 chats with the coach\n• 1 revision\n'
        '• the links from 3 tasks; the tasks stay',
      ),
      findsOneWidget,
    );
    await tap(tester, 'Delete');
    expect(api.calls, contains('delete prd'));
    expect(find.text('the workspace'), findsOneWidget);
    expect(focus.prdId, isNull);
  });

  testWidgets('someone who neither wrote nor manages it moves nothing', (
    tester,
  ) async {
    api.role = 'member';
    await pumpPrdPage(tester, api, openCoach: false);
    await tapTip(tester, 'More');
    expect(find.text('Export'), findsOneWidget);
    expect(find.text('Delete PRD'), findsNothing);
    expect(find.text('Move to a project…'), findsNothing);
  });
}
