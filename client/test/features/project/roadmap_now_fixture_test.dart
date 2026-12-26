import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/roadmap_band_scaffold.dart';
import 'package:insideout/features/project/roadmap_bands.dart';
import 'package:insideout/features/project/roadmap_node_card.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

import '_roadmap_tree_helpers.dart';

// server/internal/roadmaptime/testdata/now_cases.json holds what the server's
// reading puts under Now, Needs deadline and Next. Bands shows the same.

RoadmapNode _node(Map<String, dynamic> n, int position) => RoadmapNode(
  id: n['id'] as String,
  projectId: 'p',
  parentId: n['parentId'] as String?,
  title: n['id'] as String,
  description: '',
  status: n['status'] as String,
  position: position,
);

List<String> _band(WidgetTester tester, String label) => [
  for (final band in tester.widgetList<RoadmapBandScaffold>(
    find.byType(RoadmapBandScaffold),
  ))
    if (band.label == label)
      for (final g in band.groups)
        for (final c in g.cards) (c as RoadmapNodeCard).node.id,
];

Future<void> _pump(
  WidgetTester tester,
  List<RoadmapNode> nodes,
  RoadmapProgress progress,
) async {
  await tester.binding.setSurfaceSize(const Size(1400, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: treeSession(TreeApi())),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: RoadmapBands(
            projectId: 'p',
            nodes: nodes,
            onReload: () async {},
            progress: progress,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final file = File('../server/internal/roadmaptime/testdata/now_cases.json');
  final cases = (jsonDecode(file.readAsStringSync())['cases'] as List)
      .cast<Map<String, dynamic>>();
  for (final c in cases) {
    testWidgets('Bands agrees with Progress: ${c['name']}', (tester) async {
      final raw = (c['nodes'] as List).cast<Map<String, dynamic>>();
      List<String> ids(String key) => (c[key] as List).cast<String>();
      List<ProgressItem> items(String key) => [
        for (final id in ids(key))
          ProgressItem(id: id, title: id, status: 'pending'),
      ];
      await _pump(
        tester,
        [for (final (i, n) in raw.indexed) _node(n, i)],
        RoadmapProgress(
          now: items('now'),
          needsDeadline: items('needsDeadline'),
          next: items('next'),
          doneCount: 0,
        ),
      );
      expect(_band(tester, 'Now'), ids('now'));
      expect(_band(tester, 'needs deadline'), ids('needsDeadline'));
      expect(_band(tester, 'Next'), ids('next'));
    });
  }

  testWidgets('Later puts a goal before its sub-tasks, in their order', (
    tester,
  ) async {
    Map<String, dynamic> raw(String id, [String? parent]) => {
      'id': id,
      'parentId': parent,
      'status': 'pending',
    };
    await _pump(tester, [
      _node(raw('first'), 0),
      _node(raw('part 1', 'goal'), 0),
      _node(raw('part 2', 'goal'), 1),
      _node(raw('part 3', 'goal'), 2),
      _node(raw('goal'), 1),
    ], RoadmapProgress(now: [], needsDeadline: [], next: [], doneCount: 0));
    expect(_band(tester, 'Later'), [
      'first',
      'goal',
      'part 1',
      'part 2',
      'part 3',
    ]);
  });
}
