import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/dashboard/home_field.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

Workspace _ws(String id) => Workspace.fromJson({
  'id': id,
  'title': 'Workspace $id',
  'description': '',
  'code': 'CODE$id',
  'status': 'active',
  'memberCount': 2,
  'myRole': 'member',
  'createdAt': '2026-11-01T00:00:00Z',
});

void main() {
  testWidgets(
    'HomeField pins Commit chapter to 03 regardless of workspace count',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.reset);

      final workspaces = [for (var i = 1; i <= 5; i++) _ws('$i')];
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          child: MaterialApp(
            home: Scaffold(
              body: HomeField(
                workspaces: workspaces,
                onCreate: () {},
                onJoin: () {},
                onOpen: (_) {},
                onCapture: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Chapter 03 is Commit (step 3 of the 5-step loop), never workspace count.
      expect(find.text('CHAPTER 03 · COMMIT'), findsOneWidget);
      expect(find.text('CHAPTER 05 · COMMIT'), findsNothing);
      expect(find.text('03'), findsWidgets);

      // The index card must not stretch to the height of a 5-workspace column.
      final indexBox = tester.getSize(
        find
            .ancestor(
              of: find.text('CHAPTER 03 · COMMIT'),
              matching: find.byType(Container),
            )
            .first,
      );
      final wsCardBox = tester.getSize(
        find
            .ancestor(
              of: find.text('Workspace 5'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(indexBox.height, lessThan(wsCardBox.height * 5));
    },
  );
}
