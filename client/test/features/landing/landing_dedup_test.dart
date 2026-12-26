import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/landing/assembly_diagram.dart';
import 'package:insideout/features/landing/assembly_step.dart';
import 'package:insideout/features/landing/landing_page.dart';
import 'package:insideout/features/landing/step_peek.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/widgets/brand_mark.dart';
import 'package:provider/provider.dart';

import '../auth/_auth_test_helpers.dart';

Future<void> _pumpLanding(
  WidgetTester tester, {
  required Size size,
  String locale = 'en-US',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final session = Session()
    ..ready = true
    ..api = QuietAuthApi();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: locale),
        ),
      ],
      child: const MaterialApp(home: LandingPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('landing renders AssemblyDiagram only once with step labels', (
    tester,
  ) async {
    await _pumpLanding(tester, size: const Size(1280, 5000));

    expect(find.byType(AssemblyDiagram), findsOneWidget);
    expect(find.byType(AssemblyStep), findsNWidgets(4));
    for (final label in ['Idea', 'PRD', 'Roadmap', 'Shipped']) {
      expect(
        find.descendant(
          of: find.byType(AssemblyDiagram),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }
  });

  // new19: a lazily built band could not say where it was, and threw.
  testWidgets('scrolling on a phone throws nothing', (tester) async {
    await _pumpLanding(tester, size: const Size(390, 844));
    final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
    for (final to in [1500.0, 3000.0, 500.0, page.position.maxScrollExtent]) {
      page.position.jumpTo(to);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$to');
    }
    await tester.pumpAndSettle();
  });

  testWidgets('step peeks omit the repeated 1:1 micro-tag', (tester) async {
    await _pumpLanding(tester, size: const Size(1280, 5000));

    expect(find.byType(StepPeek), findsNWidgets(4));
    expect(find.text('1:1'), findsNothing);
  });

  testWidgets('closing CTA drops the duplicate brand mark', (tester) async {
    await _pumpLanding(tester, size: const Size(1280, 5000));

    expect(find.byType(BrandMark), findsOneWidget);
    final circles = tester.widgetList<Container>(find.byType(Container)).where((
      c,
    ) {
      final d = c.decoration;
      return d is BoxDecoration && d.shape == BoxShape.circle;
    }).toList();
    expect(circles, isEmpty);
  });

  testWidgets('desktop hero places copy beside the loop diagram', (
    tester,
  ) async {
    await _pumpLanding(tester, size: const Size(1280, 900));

    final titleRect = tester.getRect(
      find.text('Shape your idea, piece by piece.'),
    );
    final ctaRect = tester.getRect(find.text('Start shaping').first);
    final diagramRect = tester.getRect(find.byType(AssemblyDiagram));
    expect(diagramRect.left, greaterThan(titleRect.right));
    expect(diagramRect.top, lessThan(ctaRect.bottom));
  });

  testWidgets('clients band shows mobile/tablet, desktop web, and CLI/MCP', (
    tester,
  ) async {
    await _pumpLanding(tester, size: const Size(1280, 5000));

    expect(find.text('Mobile & tablet'), findsOneWidget);
    expect(find.text('Desktop web'), findsOneWidget);
    expect(find.text('CLI & MCP agents'), findsOneWidget);
  });

  testWidgets('clients band renders in zh-CN without overflow on phone', (
    tester,
  ) async {
    await _pumpLanding(tester, size: const Size(420, 5000), locale: 'zh-CN');

    expect(tester.takeException(), isNull);
    expect(find.text('手机与平板'), findsOneWidget);
    expect(find.text('桌面网页'), findsOneWidget);
    expect(find.text('CLI 与 MCP 智能体'), findsOneWidget);
  });
}
