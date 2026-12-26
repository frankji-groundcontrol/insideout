import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/theme/block_selectable.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/project/project_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

import '../prd/_prd_page_helpers.dart';
import '../project/_project_model_helpers.dart';
import '../project/_roadmap_tree_helpers.dart';

// An open page that is taken away, or deleted, says so by itself.

final _gone = ApiException('gone', status: 404, code: 'not_found');
const _closed = 'You cannot open this page';

class _ProjectApi extends TreeApi {
  var reads = 0;
  Object? fails;
  var access = 'manage';

  @override
  Future<ProjectDetail> getProject(String id) async {
    reads++;
    if (fails case final e?) throw e;
    return projectDetail({'id': id, 'access': access});
  }
}

Future<_ProjectApi> _pumpProject(WidgetTester tester) async {
  final api = _ProjectApi();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const ProjectPage(id: 'p1'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: treeSession(api)),
        ChangeNotifierProvider(create: (_) => LoopFocus()),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

void _tab(WidgetTester tester, List<AppLifecycleState> states) {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

void main() {
  testWidgets('an open project closes within half a minute', (tester) async {
    final api = await _pumpProject(tester);
    expect(find.text('Post an update'), findsOneWidget);

    // A server that is down takes nothing away.
    api.fails = ApiException('down', status: 500);
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Post an update'), findsOneWidget);

    api.fails = _gone;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Post an update'), findsNothing);
    expect(find.text(_closed), findsOneWidget);

    // Closed, it asks no more.
    final reads = api.reads;
    await tester.pump(const Duration(minutes: 2));
    expect(api.reads, reads);
  });

  testWidgets('a project shared only in part shows that', (tester) async {
    final api = await _pumpProject(tester);
    api.access = 'none';
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
    expect(find.text('Post an update'), findsNothing);
  });

  testWidgets('a hidden tab asks nothing, and at once when it is back', (
    tester,
  ) async {
    final api = await _pumpProject(tester);
    _tab(tester, [AppLifecycleState.inactive, AppLifecycleState.hidden]);
    api.fails = _gone;
    final reads = api.reads;
    await tester.pump(const Duration(minutes: 5));
    expect(api.reads, reads);

    _tab(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pumpAndSettle();
    expect(find.text(_closed), findsOneWidget);
  });

  testWidgets('a PRD that closes leaves the unsaved text to copy', (
    tester,
  ) async {
    final api = ChatsApi([]);
    await pumpPrdPage(tester, api, openCoach: false);
    final box = find.byType(EditableText);
    await tester.enterText(box.first, 'A better title');
    await tester.pump();
    api.fails['getPrd'] = _gone;
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);

    expect(find.text(_closed), findsOneWidget);
    expect(find.text('Your unsaved text'), findsOneWidget);
    expect(find.widgetWithText(BlockSelectable, 'A better title'), findsOne);
    expect(find.byType(TextField), findsNothing);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.tap(find.text('Copy'));
    await settle(tester);
    expect(copied, 'Title\n\nA better title');
  });

  testWidgets('without unsaved text only the closed page stands there', (
    tester,
  ) async {
    final api = ChatsApi([]);
    await pumpPrdPage(tester, api, openCoach: false);
    api.fails['getPrd'] = _gone;
    await tester.pump(const Duration(seconds: 30));
    await settle(tester);
    expect(find.text(_closed), findsOneWidget);
    expect(find.text('Your unsaved text'), findsNothing);
  });
}
