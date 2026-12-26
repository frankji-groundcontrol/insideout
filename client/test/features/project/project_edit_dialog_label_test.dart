import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/features/project/project_dialogs.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

import '_project_model_helpers.dart';

// rv4-USER-11: the Edit project dialog labelled its description field with the
// status-post prompt ("What's new?"), reused from the Post-an-update dialog.
// The description field must read as a description in both locales, and the
// update dialog must keep its own prompt. Rendered output, not the l10n table.

const _prompt = {'en-US': "What's new?", 'zh-CN': '有什么新进展？'};
const _description = {'en-US': 'Project description', 'zh-CN': '项目描述'};

Future<void> _open(
  WidgetTester tester,
  String locale,
  Future<Object?> Function(BuildContext context) show,
) async {
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Appearance(store: MemorySettingsStore(), locale: locale),
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => show(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  for (final locale in const ['en-US', 'zh-CN']) {
    testWidgets('Edit project labels its description as a description '
        '($locale)', (tester) async {
      await _open(
        tester,
        locale,
        (context) => showProjectEdit(
          context,
          projectDetail({
            'id': 'p1',
            'title': 'Flows',
            'description': 'old desc',
            'status': 'active',
          }).project,
          save: (_) async {},
        ),
      );

      expect(
        find.text(_prompt[locale]!),
        findsNothing,
        reason: 'the status-post prompt must not label the description field',
      );
      expect(find.text(_description[locale]!), findsOneWidget);
    });

    testWidgets('Post an update keeps its own prompt ($locale)', (
      tester,
    ) async {
      await _open(
        tester,
        locale,
        (context) => showProjectAddUpdate(context, post: (_, _) async {}),
      );

      expect(find.text(_prompt[locale]!), findsOneWidget);
      expect(find.text(_description[locale]!), findsNothing);
    });
  }

  testWidgets('a refused save keeps the dialog and what was typed', (
    tester,
  ) async {
    final posted = <String>[];
    await _open(
      tester,
      'en-US',
      (context) => showProjectAddUpdate(
        context,
        post: (_, text) async {
          posted.add(text);
          if (posted.length == 1) throw ApiException('no', status: 500);
        },
      ),
    );
    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required'), findsOneWidget);
    expect(posted, isEmpty);

    await tester.enterText(find.byType(TextField), 'Two shops signed');
    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    expect(find.text('Two shops signed'), findsOneWidget);
    expect(find.textContaining('Server hiccup'), findsOneWidget);

    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(posted, ['Two shops signed', 'Two shops signed']);
  });

  testWidgets('a project needs a name', (tester) async {
    var saves = 0;
    await _open(
      tester,
      'en-US',
      (context) => showProjectEdit(
        context,
        projectDetail({'id': 'p1', 'title': 'Flows'}).project,
        save: (_) async => saves++,
      ),
    );
    await tester.enterText(find.byType(TextField).first, ' ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required'), findsOneWidget);
    expect(saves, 0);
  });
}
