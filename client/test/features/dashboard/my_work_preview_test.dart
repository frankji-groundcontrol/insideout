import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/dashboard/my_work_root_card.dart';
import 'package:insideout/features/dashboard/my_work_section.dart';

import '../../theme/_block_test_helpers.dart';

MyRoadmapRoot _root(String title, String status, {int late = 0}) =>
    MyRoadmapRoot.fromJson({
      'node': {
        'id': title,
        'projectId': 'project',
        'title': title,
        'status': status,
      },
      'projectId': 'project',
      'projectName': 'Studio',
      'late': late,
    });

void main() {
  final roots = [
    _root('Archive', 'done'),
    _root('Release', 'validated'),
    _root('Explore', 'pending'),
    _root('Interview', 'in_progress'),
    _root('Billing', 'pending', late: 1),
    _root('Handoff', 'in_progress', late: 2),
  ];

  testWidgets(
    'phone preview prioritizes late and active work and expands in place',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        host(SingleChildScrollView(child: MyWorkPreview(roots: roots))),
      );
      List<String> visible() => tester
          .widgetList<MyWorkRootCard>(find.byType(MyWorkRootCard))
          .map((card) => card.root.read.node.title)
          .toList();
      const preview = ['Billing', 'Handoff', 'Explore'];
      expect(visible(), preview);
      expect(find.text('Open My Work'), findsOneWidget);
      await tester.tap(find.text('Show all (6)'));
      await tester.pumpAndSettle();
      expect(visible(), [...preview, 'Interview', 'Archive', 'Release']);
      expect(find.text('Open My Work'), findsOneWidget);
      await tester.tap(find.text('Show fewer'));
      await tester.pumpAndSettle();
      expect(visible(), preview);
    },
  );

  testWidgets('a list that fits does not advertise more work', (tester) async {
    await tester.pumpWidget(host(MyWorkPreview(roots: roots.take(3).toList())));
    expect(find.byType(MyWorkRootCard), findsNWidgets(3));
    expect(find.textContaining('Show all'), findsNothing);
    expect(find.text('Show fewer'), findsNothing);
  });

  testWidgets('the longest late leads, and no card names itself twice', (
    tester,
  ) async {
    MyRoadmapRoot late(String title, String day, int days) =>
        MyRoadmapRoot.fromJson({
          'node': {
            'id': title,
            'projectId': 'project',
            'title': title,
            'status': 'in_progress',
            'deadline': '${day}T12:00:00Z',
            'daysLeft': -days,
          },
          'projectId': 'project',
          'projectName': 'Studio',
          'late': 1,
          'now': [
            {
              'id': title,
              'title': title,
              'status': 'in_progress',
              'pressure': 'overdue',
            },
          ],
        });
    await tester.pumpWidget(
      host(
        MyWorkPreview(
          roots: [
            late('three', '2026-12-23', 3),
            late('one', '2026-12-25', 1),
            late('eight', '2026-12-18', 8),
          ],
        ),
      ),
    );
    expect(
      tester
          .widgetList<MyWorkRootCard>(find.byType(MyWorkRootCard))
          .map((card) => card.root.read.node.title),
      ['eight', 'three', 'one'],
    );
    expect(find.text('eight'), findsOneWidget);
    expect(find.text('8 days late'), findsOneWidget);
    expect(find.text('overdue'), findsNothing);
  });
}
