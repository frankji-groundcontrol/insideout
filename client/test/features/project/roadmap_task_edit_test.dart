import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/project_leaf_evidence.dart';
import 'package:insideout/features/project/roadmap_node_detail.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_field.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

import '_roadmap_canvas_helpers.dart';
import '_roadmap_tree_helpers.dart';

// Editing one task (end-to-end review of 2026-12-26): nothing typed is lost,
// only possible steps are offered, and a task shows its details with Edit.

class _Api extends TreeApi {
  /// Refuses the next save as the server would.
  ApiException? refuse;
  final saves = <({String? title, String? status})>[];
  var renamed = 'Search';
  var evidence = true;

  @override
  List<RoadmapNode> get all => [
    for (final n in super.all)
      n.id == 'b' ? node('b', renamed, 'r', owner: searchOwner) : n,
  ];

  @override
  Future<RoadmapNode> updateRoadmapNode(
    String nodeId, {
    String? title,
    String? description,
    String? status,
    String? deadline,
    String? deadlineReason,
    String? acceptance,
    String? ownerId,
    String? completionReason,
    Map<String, String>? base,
  }) async {
    saves.add((title: title, status: status));
    if (refuse case final e?) {
      refuse = null;
      throw e;
    }
    renamed = title ?? renamed;
    return all.firstWhere((n) => n.id == nodeId);
  }

  @override
  Future<List<NodeEvidence>> listNodeEvidence(String nodeId) async =>
      evidence ? super.listNodeEvidence(nodeId) : const [];

  @override
  Future<RoadmapProgress> roadmapProgress(String projectId) async =>
      RoadmapProgress(
        now: [
          ProgressItem.fromJson({
            'id': 'a1',
            'title': 'Refunds',
            'status': 'in_progress',
          }),
        ],
        needsDeadline: [],
        next: [],
        doneCount: 0,
      );
}

RoadmapNode _task(String status, {String reason = ''}) => RoadmapNode(
  canWrite: true,
  id: 'b',
  projectId: 'p1',
  title: 'Search',
  description: '',
  status: status,
  position: 0,
  completionReason: reason,
);

Future<void> _openEdit(WidgetTester tester, _Api api, RoadmapNode node) async {
  await tester.binding.setSurfaceSize(const Size(900, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await pumpTreeCard(tester, treeSession(api), node);
  await openNodeMenu(tester);
  await tester.tap(find.text('Edit').last);
  await tester.pumpAndSettle();
}

Future<void> _pumpDetail(
  WidgetTester tester,
  _Api api,
  RoadmapNode node,
) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<Session>.value(value: treeSession(api)),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
      ],
      child: MaterialApp(
        theme: cobaltTheme(Cobalt.light, brightness: Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(child: RoadmapNodeDetailBody(node: node)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a refused save keeps the dialog and what was typed', (
    tester,
  ) async {
    final api = _Api()..refuse = ApiException('no', status: 500);
    await _openEdit(tester, api, _task('pending'));

    await tester.enterText(find.byType(TextField).first, ' ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required'), findsOneWidget);
    expect(api.saves, isEmpty);

    await tester.enterText(find.byType(TextField).first, 'Find a shop');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Server hiccup'), findsOneWidget);
    expect(find.text('Find a shop'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(api.saves, hasLength(2));
  });

  for (final (status, offered) in [
    ('locked', ['locked', 'pending']),
    ('pending', ['locked', 'pending', 'in_progress', 'done']),
    ('in_progress', ['pending', 'in_progress', 'done']),
    ('done', ['in_progress', 'done']),
    ('validated', ['in_progress', 'validated']),
  ]) {
    testWidgets('a $status task offers only the steps the server allows', (
      tester,
    ) async {
      await _openEdit(tester, _Api(), _task(status));
      final picker = tester.widget<BlockSelect<String>>(
        find.byKey(const Key('status-picker')),
      );
      expect(picker.value, status);
      expect([for (final o in picker.options) o.value], offered);
    });
  }

  testWidgets('a task without sub-tasks opens on its details, with Edit', (
    tester,
  ) async {
    final api = _Api();
    final router = await pumpTreeRouter(tester, treeSession(api));
    router.go('/projects/p1/roadmap?view=canvas');
    await tester.pumpAndSettle();
    await tapNode(tester, stepBox('b'));
    Finder inside(Finder f) => find.descendant(
      of: find.byKey(const Key('roadmap-window-b')),
      matching: f,
    );
    expect(inside(find.byType(RoadmapNodeDetailBody)), findsOneWidget);
    expect(inside(find.text('Canvas')), findsNothing);

    await tester.tap(inside(find.text('Edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Find a shop');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // The window's title and the page below it both follow the edit.
    expect(
      tester.widget<Text>(find.byKey(const Key('roadmap-window-title-b'))).data,
      'Find a shop',
    );
    expect(
      find.descendant(of: stepBox('b'), matching: find.text('Find a shop')),
      findsOneWidget,
    );

    // Deleted in its own window: the window closes, the page stays.
    await tester.tap(inside(find.byType(PopupMenuButton<String>)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('roadmap-window-b')), findsNothing);
    expect(stepBox('b'), findsNothing);
  });

  testWidgets('the headings of the details read in the light theme', (
    tester,
  ) async {
    await _pumpDetail(tester, _Api(), _task('pending'));
    final heading = find.text('Evidence');
    expect(
      tester.widget<Text>(heading).style!.color,
      Cobalt.of(tester.element(heading)).fgPrimary,
    );
  });

  testWidgets('the reason for done stands where the evidence would be', (
    tester,
  ) async {
    final node = _task('done', reason: 'shown to the team');
    await _pumpDetail(tester, _Api()..evidence = false, node);
    const line = 'Why this is done: shown to the team';
    expect(find.text(line), findsOneWidget);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) =>
            Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        child: MaterialApp(
          home: Scaffold(
            body: LeafEvidenceCard(node: node, rows: const []),
          ),
        ),
      ),
    );
    expect(find.text(line), findsOneWidget);
  });

  testWidgets('a task nobody owns still names who is in charge', (
    tester,
  ) async {
    final api = _Api()
      ..glance = {
        'inCharge': {'userId': 'u-olive', 'name': 'Olive Grant'},
      };
    await _pumpDetail(tester, api, _task('pending'));
    expect(find.text('Olive Grant (fallback owner)'), findsOneWidget);
  });

  testWidgets('Progress names an inherited owner', (tester) async {
    await pumpTreeRouter(
      tester,
      treeSession(_Api()),
    ).then((router) => router.go('/projects/p1/roadmap'));
    await tester.pumpAndSettle();
    expect(find.text('Owner: dana (from Payments)'), findsOneWidget);
  });
}
