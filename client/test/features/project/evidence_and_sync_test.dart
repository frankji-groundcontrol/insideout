import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/project_leaf_evidence.dart';
import 'package:insideout/features/project/project_update_card.dart';

import '../../theme/_block_test_helpers.dart';
import '_project_model_helpers.dart';
import '_roadmap_tree_helpers.dart';

void main() {
  testWidgets('evidence shows when it was seen and where', (tester) async {
    await tester.pumpWidget(
      host(
        LeafEvidenceCard(
          node: TreeApi().all.first,
          rows: [
            evidenceRow({
              'kind': 'validation',
              'detail': 'Two shops paid by card',
              'sourceUrl': 'https://example.com/x',
              'observedAt': '2026-12-10T00:00:00Z',
            }),
            evidenceRow({
              'kind': 'activity',
              'committedAt': '2026-12-03T12:00:00Z',
            }),
            evidenceRow({'kind': 'review', 'sourceUrl': 'Shop visit'}),
          ],
        ),
      ),
    );
    expect(find.text('2026-12-10'), findsOneWidget);
    expect(find.text('2026-12-03'), findsOneWidget);
    expect(
      find.text('https://example.com/x', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Shop visit'), findsOneWidget);
  });

  testWidgets('a synced commit is not credited to whoever pressed Sync', (
    tester,
  ) async {
    Widget card(String content, [String? committedAt]) => ProjectUpdateCard(
      update: ProjectUpdate.fromJson({
        'id': 'u',
        'kind': 'progress',
        'content': content,
        'createdAt': DateTime.now().toIso8601String(),
        'authorId': 'o',
        'committedAt': ?committedAt,
        'authorName': 'Olive Grant',
      }),
      onEdit: (_, _) async {},
      onRemove: (_) async {},
      onWrote: () async {},
      mayChange: false,
    );
    await tester.pumpWidget(
      host(card('[github 7fd1a60] Merge pull request #6 - The Octocat')),
    );
    expect(find.textContaining('Synced by Olive Grant'), findsOneWidget);
    expect(find.textContaining('Committed'), findsNothing);
    await tester.pumpWidget(
      host(card('[github 7fd1a60] Fix - The Octocat', '2026-01-02T12:00:00Z')),
    );
    expect(
      find.text('Committed 2026-01-02 · Synced by Olive Grant · just now'),
      findsOneWidget,
    );
    await tester.pumpWidget(host(card('Shipped')));
    expect(find.textContaining('Synced by'), findsNothing);
  });
}
