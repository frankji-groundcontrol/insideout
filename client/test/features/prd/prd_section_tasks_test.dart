import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';

import '_prd_page_helpers.dart';

class _Api extends ChatsApi {
  _Api() : super([]);

  @override
  Future<List<PrdTask>> listPrdTasks(String prdId) async => const [
    PrdTask(
      id: 'n1',
      projectId: 'p1',
      title: 'Refunds',
      status: 'pending',
      section: 'risks',
      changed: true,
    ),
  ];
}

void main() {
  testWidgets('a section names its tasks, and a link opens the page at it', (
    tester,
  ) async {
    await pumpPrdPage(tester, _Api(), openCoach: false, section: 'risks');
    expect(find.text('Tasks from this section (1)'), findsOneWidget);
    expect(find.text('To do · this section changed since'), findsOneWidget);
    final heading = tester.getRect(find.text('Risks & Open Questions'));
    expect(heading.top, inInclusiveRange(0, 900), reason: 'the last section');
  });

  testWidgets('without a section the page opens at the top', (tester) async {
    await pumpPrdPage(tester, _Api(), openCoach: false);
    final heading = tester.getRect(find.text('Risks & Open Questions'));
    expect(heading.top, greaterThan(900));
  });
}
