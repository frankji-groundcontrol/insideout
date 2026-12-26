import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';

import '_roadmap_tree_helpers.dart';

// Two people edit one task (R4.3): the save says what its texts were based on,
// and a text that somebody else changed meanwhile is shown, not erased.
class _Api extends TreeApi {
  final sent = <(String?, Map<String, String>?)>[];
  static const _mia = 'Mia: take cards too';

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
    sent.add((description, base));
    if (base?['description'] != _mia) {
      throw ApiException('changed', status: 409, code: 'node_changed');
    }
    return all.first;
  }

  @override
  Future<RoadmapNodeRead> readRoadmapNode(String nodeId) async =>
      RoadmapNodeRead(
        node: RoadmapNode(
          id: nodeId,
          projectId: 'p1',
          title: 'Another title',
          description: _mia,
          status: 'pending',
          position: 0,
          editorName: 'Mia',
        ),
        ancestors: const [],
        projectId: 'p1',
        projectName: 'Loop project',
      );
}

void main() {
  testWidgets('a text changed meanwhile is shown before it is replaced', (
    tester,
  ) async {
    final api = _Api();
    await pumpTreeCard(tester, treeSession(api), api.all[1]);
    await openNodeMenu(tester);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextField, 'Take money reliably');
    await tester.enterText(field, 'Olive: take money');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Changed meanwhile by Mia: “Mia: take cards too”. '
        'Save again to put your text in its place.',
      ),
      findsOneWidget,
    );
    expect(find.text('Olive: take money'), findsOneWidget);
    // Only the text being written is in question, not the title.
    expect(find.textContaining('Another title'), findsNothing);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Olive: take money'), findsNothing);
    expect(
      [for (final (_, base) in api.sent) base],
      [
        {'description': 'Take money reliably'},
        {'description': 'Mia: take cards too'},
      ],
    );
  });
}
