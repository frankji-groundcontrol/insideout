import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/auth/login_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_field.dart';
import 'package:provider/provider.dart';

import '_auth_test_helpers.dart';

class _Api extends QuietAuthApi {
  Object failure = ApiException('no', status: 401);
  int calls = 0;

  @override
  Future<UserProfile> login(String email, String password) async {
    calls++;
    throw failure;
  }
}

Finder _field(String label) => find.descendant(
  of: find.widgetWithText(BlockField, label),
  matching: find.byType(TextField),
);

Future<_Api> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = _Api();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(
          value: Session()
            ..ready = true
            ..api = api,
        ),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        ),
      ],
      child: const MaterialApp(home: LoginPage()),
    ),
  );
  await tester.pumpAndSettle();
  return api;
}

void main() {
  // R1.7: the first letters typed were lost. On a phone the keyboard would
  // cover the form.
  testWidgets('the email has the cursor, but on a phone', (tester) async {
    bool typing() => tester
        .widget<EditableText>(find.byType(EditableText).first)
        .focusNode
        .hasFocus;
    await _pump(tester, size: const Size(1200, 900));
    expect(typing(), isTrue);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester);
    expect(typing(), isFalse);
  });

  // new1: Tab went to the page behind, and Enter there opened Register.
  testWidgets('Tab goes from the email to the password and never outside', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(_field('Email'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    bool focused(Finder f) =>
        tester.widget<TextField>(f).focusNode!.hasPrimaryFocus;
    expect(focused(_field('Password')), isTrue);
    for (var i = 0; i < 25; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final at = FocusManager.instance.primaryFocus!.context!;
      expect(
        at.findAncestorWidgetOfExactType<AppBar>() == null &&
            at.findAncestorWidgetOfExactType<LoginPage>() != null &&
            at.findAncestorWidgetOfExactType<Scaffold>() == null,
        isTrue,
        reason: 'Tab $i left the door',
      );
    }
    expect(find.bySemanticsLabel('Start shaping'), findsNothing);
  });

  // new7, age3: a lockout and a dead line read as a wrong password.
  testWidgets('only a refused password is called wrong', (tester) async {
    final api = await _pump(tester);
    await tester.enterText(_field('Email'), 'ada@x.test');
    await tester.enterText(_field('Password'), 'right');
    for (final (failure, words) in [
      (ApiException('no', status: 401), 'Invalid email or password'),
      (ApiException('slow', status: 429), 'Too many attempts'),
      (ApiException('boom', status: 500), 'Server hiccup'),
      (
        DioException(requestOptions: RequestOptions(path: '/auth/login')),
        'Network problem',
      ),
    ]) {
      api.failure = failure;
      await tester.tap(find.text('Log in').last);
      await tester.pumpAndSettle();
      expect(find.textContaining(words), findsOneWidget);
    }
    expect(api.calls, 4);
  });
}
