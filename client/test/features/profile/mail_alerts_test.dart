import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/profile/profile_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:provider/provider.dart';

import '../project/_roadmap_tree_helpers.dart';

class _Api extends TreeApi {
  bool? sent;

  @override
  Future<UserProfile> updateMe({
    required String username,
    required String bio,
    required List<String> keywords,
    bool? mailAlerts,
  }) async {
    sent = mailAlerts;
    return UserProfile(
      id: 'u',
      email: 'a@b.c',
      username: username,
      bio: bio,
      keywords: keywords,
      mailAlerts: mailAlerts ?? true,
    );
  }
}

void main() {
  testWidgets('the emails about urgent things can be switched off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _Api();
    final session = Session()
      ..ready = true
      ..api = api
      ..user = UserProfile(
        id: 'u',
        email: 'a@b.c',
        username: 'Ana',
        bio: '',
        keywords: const [],
      );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: session),
          ChangeNotifierProvider(create: (_) => LoopFocus()),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: 'en-US'),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const ProfilePage()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Email me when something urgent waits'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(api.sent, isFalse);
    expect(session.user!.mailAlerts, isFalse);
    expect(tester.takeException(), isNull);
  });
}
