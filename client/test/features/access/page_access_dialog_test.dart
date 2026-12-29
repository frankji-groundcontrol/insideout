import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/access/page_access_dialog.dart';
import 'package:insideout/features/project/roadmap_glance_lines.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

/// A page in memory: every change is recorded, then read back.
class _Api extends ApiClient {
  _Api()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  var restricted = false;
  final grants = <String, PageGrant>{'u-sam': (level: 'view', below: true)};
  final calls = <String>[];
  var refuse = false;

  @override
  Future<PageAccess> pageAccess(PageKind kind, String id) async => PageAccess(
    restricted: restricted,
    open: !restricted,
    people: [
      const PagePerson(
        userId: 'u-me',
        name: 'mira',
        level: 'manage',
        reason: 'project_owner',
      ),
      for (final MapEntry(key: user, value: grant) in grants.entries)
        PagePerson(
          userId: user,
          name: user.substring(2),
          level: grant.level,
          reason: 'grant',
          sourceId: id,
          grant: grant,
        ),
    ],
  );

  @override
  Future<List<WorkspaceMember>> listMembers(String id) async => [
    for (final n in ['me', 'sam', 'lee'])
      WorkspaceMember(userId: 'u-$n', username: n, email: '', role: 'member'),
  ];

  @override
  Future<void> restrictPage(PageKind kind, String id, bool value) async {
    if (refuse) throw ApiException('no', status: 403);
    calls.add('restrict ${kind.path}/$id $value');
    restricted = value;
  }

  @override
  Future<void> sharePage(
    PageKind kind,
    String id,
    String userId,
    PageGrant grant, {
    String? noticeId,
  }) async {
    calls.add('share $userId ${grant.level} ${grant.below}');
    grants[userId] = grant;
  }

  @override
  Future<void> unsharePage(PageKind kind, String id, String userId) async {
    calls.add('unshare $userId');
    grants.remove(userId);
  }
}

Future<_Api> _open(WidgetTester tester, {PageKind kind = PageKind.task}) async {
  final api = _Api();
  final session = Session()
    ..ready = true
    ..api = api;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showPageAccess(
              context,
              kind: kind,
              id: 'n1',
              title: 'Payments',
              workspaceId: 'w1',
              hasParent: true,
            ),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return api;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('restricts a page and lets it follow again', (tester) async {
    final api = await _open(tester);
    expect(
      find.text('Everyone in the workspace can view this page.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Only named people'));
    expect(
      find.text('Only the people below can open this page.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Follow the page above'));
    expect(api.calls, [
      'restrict roadmap/n1 true',
      'restrict roadmap/n1 false',
    ]);
  });

  testWidgets('adds someone, offering only those not on the page yet', (
    tester,
  ) async {
    final api = await _open(tester);
    await _tap(tester, find.byKey(const Key('access-person')));
    expect(find.text('lee'), findsWidgets);
    expect(find.text('me'), findsNothing); // always manages it
    await tester.tap(find.text('lee').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Add'));
    expect(api.calls, ['share u-lee view true']);
    expect(find.text('lee'), findsOneWidget);
  });

  testWidgets('changes a level and takes a share back', (tester) async {
    final api = await _open(tester);
    await _tap(tester, find.text('Can view').first);
    await tester.tap(find.text('Can edit').last);
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Stop sharing with sam'));
    expect(api.calls, ['share u-sam edit true', 'unshare u-sam']);
    expect(find.text('sam'), findsNothing);
  });

  testWidgets('a PRD has no pages below, and a refusal shows in the dialog', (
    tester,
  ) async {
    final api = await _open(tester, kind: PageKind.prd);
    expect(find.text('This page and below'), findsNothing);
    api.refuse = true;
    await _tap(tester, find.text('Only named people'));
    expect(find.text('You do not have permission to do that'), findsOneWidget);
    expect(find.text('sam'), findsOneWidget);
  });

  test('a blocker the reader cannot open says whom to ask and its date', () {
    final t = Appearance(store: MemorySettingsStore(), locale: 'en-US').t;
    expect(
      roadmapLinkName(
        t,
        RoadmapLink.fromJson({
          'id': 'x',
          'ownerName': 'Priya',
          'deadline': '2026-12-30T00:00:00Z',
        }),
      ),
      'Restricted task (Priya, Due 2026-12-30)',
    );
    expect(
      roadmapLinkName(t, const RoadmapLink(id: 'x', title: 'Ledger')),
      'Ledger',
    );
  });
}
