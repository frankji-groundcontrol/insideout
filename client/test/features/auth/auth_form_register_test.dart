import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/auth/auth_door.dart';
import 'package:insideout/features/auth/auth_form.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

// USER-16: the server answers 403 for "registration is closed", "an
// invitation is required" and "invalid or expired invitation", yet the
// register form turned every failure into "Could not create account. Please
// try again." — advice that cannot succeed when the code is the problem. A 403
// now says the invitation is the problem; any other failure names its own
// cause (new4: the one generic line helped nobody).
class _RegisterApi extends ApiClient {
  _RegisterApi(this.failure)
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  final ApiException failure;

  @override
  Future<String> authConfig() async => 'invitation_only';

  @override
  Future<UserProfile> register(
    String email,
    String password,
    String username, {
    String inviteCode = '',
  }) async => throw failure;
}

typedef _Copy = ({String locale, String submit, String invite, String generic});

const _en = (
  locale: 'en-US',
  submit: 'Create account',
  invite:
      'That invitation code is missing, invalid or expired. Check it, or ask an admin for a new invitation.',
  generic: 'Server hiccup — try again',
);

const _zh = (
  locale: 'zh-CN',
  submit: '创建账号',
  invite: '邀请码缺失、无效或已过期。请检查邀请码，或向管理员索取新的邀请。',
  generic: '服务器开小差了，请稍后重试',
);

// Fill the form, press submit, and let the failure land.
Future<void> _submitRegister(
  WidgetTester tester,
  _Copy copy,
  ApiException failure,
) async {
  final session = Session();
  session.ready = true;
  session.api = _RegisterApi(failure);
  await tester.binding.setSurfaceSize(const Size(900, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: copy.locale),
        ),
      ],
      child: MaterialApp(
        home: AuthDoor(
          greeting: 'Register',
          onClose: () {},
          child: const AuthForm(prompt: AuthPrompt.register),
        ),
      ),
    ),
  );
  // authConfig() answers invitation_only, which reveals the code field.
  await tester.pumpAndSettle();

  // Field order: email, display name, invitation code, password.
  final fields = find.byType(TextField);
  expect(fields, findsNWidgets(4));
  await tester.enterText(fields.at(0), 'ada@example.com');
  await tester.enterText(fields.at(1), 'Ada');
  await tester.enterText(fields.at(2), 'STALE-CODE');
  await tester.enterText(fields.at(3), 'password123');
  await tester.tap(find.text(copy.submit));
  await tester.pumpAndSettle();
}

void main() {
  // new4: every mistake got the same sentence and no field was marked.
  testWidgets('a used email is marked, with the way to log in below', (
    tester,
  ) async {
    await _submitRegister(tester, _en, ApiException('taken', status: 409));
    expect(
      find.text('This email already has an account. Log in instead.'),
      findsOneWidget,
    );
    expect(find.text('Log in instead'), findsOneWidget);
  });

  testWidgets('each wrong field says why before anything is sent', (
    tester,
  ) async {
    await _submitRegister(tester, _en, ApiException('unused', status: 409));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'nina.example');
    await tester.enterText(fields.at(1), ' ');
    await tester.enterText(fields.at(3), 'short');
    await tester.tap(find.text(_en.submit));
    await tester.pumpAndSettle();
    expect(find.text('Enter an email like name@example.com.'), findsOneWidget);
    expect(find.text('This field is required'), findsOneWidget);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    // Typing takes the mark away.
    await tester.enterText(fields.at(0), 'nina@example.com');
    await tester.pump();
    expect(find.text('Enter an email like name@example.com.'), findsNothing);
  });

  for (final copy in [_en, _zh]) {
    testWidgets('a rejected invitation (403) says so in ${copy.locale}', (
      tester,
    ) async {
      await _submitRegister(
        tester,
        copy,
        ApiException('invalid or expired invitation', status: 403),
      );

      expect(find.text(copy.invite), findsOneWidget);
      expect(find.text(copy.generic), findsNothing);
    });

    testWidgets('a server fault says so, not the invitation, in '
        '${copy.locale}', (tester) async {
      await _submitRegister(
        tester,
        copy,
        ApiException('internal error', status: 500),
      );

      expect(find.text(copy.generic), findsOneWidget);
      expect(find.text(copy.invite), findsNothing);
    });
  }
}
