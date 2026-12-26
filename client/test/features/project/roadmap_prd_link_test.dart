import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/roadmap_prd_link.dart';

import '_roadmap_tree_helpers.dart';

// A task that comes from a PRD section: its mark, the text in its details, and
// the picker. What the reader may see is the server's: no link, no mark.

class _Api extends TreeApi {
  final links = <({String node, String section, String? prd})>[];
  var before = true;

  @override
  Future<PrdLinkText> nodePrdText(String nodeId) async => PrdLinkText(
    text: 'Refund within a day',
    before: before ? 'Refund within a week' : null,
  );

  @override
  Future<RoadmapNode> linkNodePrd(
    String nodeId, {
    required String section,
    String? prdId,
  }) async {
    links.add((node: nodeId, section: section, prd: prdId));
    before = false;
    return _node();
  }

  @override
  Future<List<WorkspacePrd>> listWorkspacePrds(String workspaceId) async => [
    for (final (id, title, project) in [
      ('prd-0', 'Search', null),
      ('prd-1', 'Payments', 'p1'),
    ])
      WorkspacePrd(
        id: id,
        title: title,
        status: 'approved',
        authorName: '',
        updatedAt: '2026-12-01T00:00:00Z',
        projectId: project,
      ),
  ];
}

const _link = PrdLink(
  prdId: 'prd-1',
  title: 'Payments',
  section: 'goals',
  changed: true,
);

RoadmapNode _node({PrdLink? prd}) => RoadmapNode(
  id: 'a1',
  projectId: 'p1',
  title: 'Refunds',
  description: '',
  status: 'pending',
  position: 0,
  canWrite: true,
  prd: prd,
);

Future<void> _open(WidgetTester tester, String item) async {
  await openNodeMenu(tester);
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the details show both texts and take the new one as checked', (
    tester,
  ) async {
    final api = _Api();
    await pumpTreeCard(tester, treeSession(api), _node(prd: _link));
    expect(find.byIcon(Icons.difference_outlined), findsOneWidget);

    await _open(tester, 'Details');
    expect(find.textContaining('Refund within a day'), findsOneWidget);
    expect(find.textContaining('Refund within a week'), findsOneWidget);

    await tester.ensureVisible(find.text('Mark as checked'));
    await tester.tap(find.text('Mark as checked'));
    await tester.pumpAndSettle();
    expect(api.links, [(node: 'a1', section: 'goals', prd: null)]);
    expect(find.textContaining('Refund within a week'), findsNothing);
    expect(find.text('Mark as checked'), findsNothing);
  });

  testWidgets('linking starts from the PRD that built the project', (
    tester,
  ) async {
    final api = _Api();
    await pumpTreeCard(tester, treeSession(api), _node());
    expect(find.byIcon(Icons.description_outlined), findsNothing);

    await _open(tester, 'PRD section…');
    expect(find.text('Remove link'), findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.links, [(node: 'a1', section: 'requirements', prd: 'prd-1')]);
  });

  testWidgets('an opened task names its section in a button of its own width', (
    tester,
  ) async {
    await pumpTreeCard(tester, treeSession(_Api()), _node());
    final context = tester.element(find.text('Refunds'));
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => Material(
          child: Align(
            child: PrdLinkButton(
              node: _node(prd: _link),
              onReload: () async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('The PRD changed: Goals & Success Metrics'), findsOne);
    expect(tester.getSize(find.byType(PrdLinkButton)).width, lessThan(600));

    tester.view.physicalSize = const Size(300, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'no overflow on a phone');
    expect(
      tester.getSize(find.byType(PrdLinkButton)).width,
      lessThanOrEqualTo(300),
    );
  });

  testWidgets('a link can be removed', (tester) async {
    final api = _Api();
    await pumpTreeCard(tester, treeSession(api), _node(prd: _link));
    await _open(tester, 'PRD section…');
    await tester.tap(find.text('Remove link'));
    await tester.pumpAndSettle();
    expect(api.links, [(node: 'a1', section: '', prd: null)]);
  });
}
