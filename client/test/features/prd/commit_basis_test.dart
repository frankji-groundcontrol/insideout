import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/commit_basis.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

import 'coach_agent_harness.dart';

class _Api extends FakeApi {
  _Api(this.facts, this.goals);

  final List<PrdFact> facts;
  final String goals;

  @override
  Future<PrdCoaching> prdCoaching(String prdId) async =>
      PrdCoaching(facts: facts, findings: findings);

  @override
  Future<Prd> getPrd(String id) async => Prd.fromJson({
    'id': id,
    'workspaceId': 'w1',
    'authorId': 'u1',
    'title': 'Shifts',
    'status': 'draft',
    'sections': {'goals': goals},
    'createdAt': '2026-12-25T00:00:00Z',
    'updatedAt': '2026-12-25T00:00:00Z',
  });
}

Future<void> _show(
  WidgetTester tester,
  List<PrdFact> facts, {
  String goals = '',
  List<ReviewFinding> findings = const [],
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          key: UniqueKey(),
          create: (_) =>
              Session()..api = (_Api(facts, goals)..findings = findings),
        ),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: CommitBasis(prdId: 'p1')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

const _finding = ReviewFinding(
  id: 'f1',
  section: 'goals',
  severity: 'major',
  issue: 'No measure.',
);

void main() {
  testWidgets('says what is open; what the person said is folded below', (
    tester,
  ) async {
    await _show(
      tester,
      const [
        PrdFact(kind: 'said', topic: 'offline', text: 'No signal in cellars'),
        PrdFact(kind: 'said', topic: 'who', text: 'Nurses on wards'),
        PrdFact(kind: 'unknown', topic: 'risk', text: ''),
        PrdFact(kind: 'unknown', topic: 'proof', text: ''),
      ],
      goals: 'Fine.\nOPEN QUESTION: how many?\n[ASSUMPTION] x\n待确认：谁？',
      findings: [_finding],
    );
    expect(find.textContaining('Biggest risk'), findsOneWidget);
    expect(find.textContaining('without an answer yet: 1.'), findsOneWidget);
    expect(find.textContaining('open question: 3.'), findsOneWidget);
    expect(find.textContaining('last review: 1.'), findsOneWidget);
    expect(find.text('For whom: Nurses on wards'), findsNothing);
    await tester.tap(find.text('What you told the coach'));
    await tester.pumpAndSettle();
    expect(find.text('For whom: Nurses on wards'), findsOneWidget);
    expect(find.text('No signal in cellars'), findsOneWidget);
  });

  testWidgets('a PRD written without the coach shows only its gaps', (
    tester,
  ) async {
    await _show(tester, const [], goals: 'OPEN QUESTION: how many?');
    expect(find.byType(Text), findsOneWidget);
    expect(find.textContaining('open question: 1.'), findsOneWidget);
    await _show(tester, const []);
    expect(find.byType(Text), findsNothing);
  });
}
