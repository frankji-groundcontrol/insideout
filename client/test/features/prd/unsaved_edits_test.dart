import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/features/prd/unsaved_edits.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

class _In extends Session {
  _In(this.signedIn);
  final bool signedIn;
  @override
  bool get isSignedIn => signedIn;
}

void main() {
  /// A page with [edits] on the router's own exit rule, and a tap to leave it.
  Future<void> leave(
    WidgetTester tester, {
    required bool edits,
    bool signedIn = true,
  }) async {
    bool hasEdits() => edits;
    watchEdits(hasEdits);
    addTearDown(() => unwatchEdits(hasEdits));
    final router = GoRouter(
      initialLocation: '/prd/1',
      routes: [
        GoRoute(
          path: '/prd/:id',
          builder: (c, s) => TextButton(
            onPressed: () => c.go('/prd/2'),
            child: Text('prd ${s.pathParameters['id']}'),
          ),
          onExit: (c, _) => mayLeaveEdits(c),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<Session>(create: (_) => _In(signedIn)),
          ChangeNotifierProvider(create: (_) => Appearance(locale: 'en-US')),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('prd 1'));
    await tester.pumpAndSettle();
  }

  testWidgets('unsaved edits ask; Stay stays and Leave leaves', (tester) async {
    await leave(tester, edits: true);
    await tester.tap(find.text('Stay'));
    await tester.pumpAndSettle();
    expect(find.text('prd 1'), findsOneWidget);
    await tester.tap(find.text('prd 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('prd 2'), findsOneWidget);
  });

  testWidgets('typed text counts, except where a page watches its own', (
    tester,
  ) async {
    final page = TextEditingController();
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          key: key,
          body: TextField(controller: page),
        ),
      ),
    );
    bool holds() => holdsText(Navigator.of(key.currentContext!).context);
    expect(holds(), isFalse);
    page.text = 'typed';
    expect(holds(), isTrue);

    bool saved() => false;
    watchEdits(saved);
    addTearDown(() => unwatchEdits(saved));
    expect(holds(), isFalse);

    // A form over that page is not the page's to watch.
    showDialog<void>(
      context: key.currentContext!,
      builder: (_) => const Dialog(child: TextField()),
    );
    await tester.pumpAndSettle();
    expect(holds(), isFalse);
    await tester.enterText(find.byType(TextField).last, 'more');
    expect(holds(), isTrue);
  });

  testWidgets('without edits nothing asks', (tester) async {
    await leave(tester, edits: false);
    expect(find.text('prd 2'), findsOneWidget);
  });

  testWidgets('signed out nothing asks', (tester) async {
    await leave(tester, edits: true, signedIn: false);
    expect(find.text('prd 2'), findsOneWidget);
  });
}
