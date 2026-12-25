import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/commit_basis.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

import 'coach_agent_harness.dart';

class _Api extends FakeApi {
  _Api(this.facts);

  final List<PrdFact> facts;

  @override
  Future<PrdCoaching> prdCoaching(String prdId) async =>
      PrdCoaching(facts: facts);

  @override
  Future<Prd> getPrd(String id) async => Prd.fromJson({
    'id': id,
    'workspaceId': 'w1',
    'authorId': 'u1',
    'title': 'Shifts',
    'status': 'draft',
    'sections': {'goals': 'Fine.\nOPEN QUESTION: how many?\n[ASSUMPTION] x'},
    'createdAt': '2026-12-25T00:00:00Z',
    'updatedAt': '2026-12-25T00:00:00Z',
  });
}

Future<void> _show(WidgetTester tester, List<PrdFact> facts) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => Session()..api = _Api(facts)),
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

void main() {
  testWidgets('shows the facts, what is not settled and the marked gaps', (
    tester,
  ) async {
    await _show(tester, const [
      PrdFact(kind: 'said', topic: 'who', text: 'Nurses on wards'),
      PrdFact(kind: 'unknown', topic: 'risk', text: ''),
    ]);
    expect(find.text('For whom: Nurses on wards'), findsOneWidget);
    expect(find.textContaining('Biggest risk'), findsOneWidget);
    expect(find.textContaining('open question: 2.'), findsOneWidget);
  });

  testWidgets('says nothing about a PRD written without the coach', (
    tester,
  ) async {
    await _show(tester, const []);
    expect(find.byType(Text), findsNothing);
  });
}
