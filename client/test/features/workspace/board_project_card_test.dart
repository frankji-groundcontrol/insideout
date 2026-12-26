import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/workspace/board_project_card.dart';

import '../../theme/_block_test_helpers.dart';

void main() {
  testWidgets('a partially shared project never reports progress', (
    tester,
  ) async {
    final project = Project.fromJson({
      'id': 'project',
      'workspaceId': 'workspace',
      'title': 'Shared task',
      'access': 'none',
      'status': '',
      'createdAt': '2026-01-01T00:00:00Z',
    });
    await tester.pumpWidget(
      host(
        BoardProjectCard(
          project: project,
          progressFor: (_) =>
              fail('A withheld project has no progress endpoint'),
          onOpen: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Shared task'), findsOneWidget);
    expect(find.text('Now 0 · Done 0'), findsNothing);
  });
}
