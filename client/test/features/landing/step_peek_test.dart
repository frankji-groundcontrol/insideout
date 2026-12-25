import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/landing/step_peek.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

void main() {
  Future<void> pumpPeek(
    WidgetTester tester,
    PeekKind kind, {
    String locale = 'en-US',
    Size size = const Size(420, 600),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) =>
            Appearance(store: MemorySettingsStore(), locale: locale),
        child: MaterialApp(
          home: Scaffold(
            body: Center(child: StepPeek(kind: kind)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the shipped peek shows three commit short hashes, all hex', (
    tester,
  ) async {
    await pumpPeek(tester, PeekKind.shipped);

    // The hashes are the only monospace text in the peek.
    final hashes = [
      for (final text in tester.widgetList<Text>(find.byType(Text)))
        if (text.style?.fontFamily == 'monospace') text.data!,
    ];
    expect(hashes, hasLength(3));
    for (final hash in hashes) {
      expect(
        hash,
        matches(RegExp(r'^[0-9a-f]{7}$')),
        reason: 'a git short hash is seven hex digits',
      );
    }
    expect(find.text('PR #42: offline comment queue'), findsOneWidget);
  });

  testWidgets('idea, prd, and roadmap peeks show concrete sample copy', (
    tester,
  ) async {
    await pumpPeek(tester, PeekKind.idea);
    expect(tester.takeException(), isNull);
    expect(find.text('Offline reading mode'), findsOneWidget);

    await pumpPeek(tester, PeekKind.prd);
    expect(tester.takeException(), isNull);
    expect(find.text('v0.1 · Problem & scope'), findsOneWidget);

    await pumpPeek(tester, PeekKind.roadmap);
    expect(tester.takeException(), isNull);
    expect(find.text('Cache spec payloads'), findsOneWidget);
    expect(find.text('Queue draft comments'), findsOneWidget);
  });

  testWidgets('concrete peeks render in zh-CN on phone without overflow', (
    tester,
  ) async {
    for (final kind in PeekKind.values) {
      await pumpPeek(tester, kind, locale: 'zh-CN', size: const Size(390, 600));
      expect(tester.takeException(), isNull, reason: 'overflow on $kind');
    }
    expect(find.text('v0.1 · 本地缓存与发布'), findsNothing);
    await pumpPeek(tester, PeekKind.idea, locale: 'zh-CN');
    expect(find.text('离线阅读模式'), findsOneWidget);
  });
}
