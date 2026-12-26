import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/workspace/ideas_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

class _Api extends ApiClient {
  _Api(this.ideas)
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  final List<Idea> ideas;

  @override
  Future<Workspace> getWorkspace(String id) async => Workspace(
    id: id,
    title: 'InsideOut Demo Team',
    description: '',
    code: 'DEMO',
    memberCount: 1,
    myRole: 'admin',
    status: 'active',
    createdAt: '2026-12-01T00:00:00Z',
  );

  @override
  Future<List<Idea>> listIdeas(String workspaceId) async => ideas;

  @override
  Future<List<Project>> listProjects(String workspaceId) async => [];
}

void main() {
  testWidgets(
    'ideas wall shows breadcrumb, status badge, Created label, and Open PRD',
    (tester) async {
      final session = Session()
        ..ready = true
        ..api = _Api([
          Idea.fromJson({
            'id': 'i1',
            'workspaceId': 'ws1',
            'authorId': 'u1',
            'title': 'In-app changelog widget',
            'content': 'Users keep asking what changed after each release.',
            'status': 'converted',
            'prdId': 'prd-1',
            'createdAt': DateTime.now()
                .subtract(const Duration(days: 1))
                .toUtc()
                .toIso8601String(),
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          }),
        ]);
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: session),
            ChangeNotifierProvider(
              create: (_) =>
                  Appearance(store: MemorySettingsStore(), locale: 'en-US'),
            ),
            ChangeNotifierProvider(create: (_) => LoopFocus()),
          ],
          child: const MaterialApp(home: IdeasPage(workspaceId: 'ws1')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('InsideOut Demo Team'), findsOneWidget);
      expect(find.text('Ideas'), findsNWidgets(2));
      expect(find.textContaining('convert it into a PRD'), findsOneWidget);
      expect(find.text('Converted'), findsOneWidget);
      expect(find.textContaining('Created '), findsOneWidget);
      expect(find.text('Open PRD'), findsOneWidget);
      expect(find.text('No tags. No folders.'), findsNothing);
      expect(find.textContaining('touched '), findsNothing);
    },
  );
}
