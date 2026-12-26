import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/prd/coach_bubble.dart';
import 'package:insideout/features/prd/coach_pictures.dart';
import 'package:insideout/features/prd/coach_window.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var n = 0;

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: () => setState(() => n++), child: Text('n=$n'));
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    Size size, {
    int replies = 0,
    Widget child = const _Counter(),
    bool beside = false,
    bool busy = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) =>
            Appearance(store: MemorySettingsStore(), locale: 'en-US'),
        child: MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                if (beside)
                  TextButton(onPressed: () {}, child: const Text('page')),
                CoachWindow(replies: replies, busy: busy, child: child),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Rect window(WidgetTester tester) => tester.getRect(
    find
        .ancestor(of: find.text('PRD Coach'), matching: find.byType(Positioned))
        .last,
  );
  final bar = find.byKey(const Key('coach-window-bar'));
  final corner = find.byKey(const Key('roadmap-window-resize-corner'));

  testWidgets('a bubble opens it; it moves, resizes, closes and stays put', (
    tester,
  ) async {
    await pump(tester, const Size(1400, 900));
    expect(find.text('PRD Coach'), findsNothing);
    final bubble = tester.getSemantics(find.byIcon(Icons.chat_bubble));
    expect(bubble.label, 'Open the coach');
    expect(bubble.tooltip, isEmpty);
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Open the coach'), findsNothing);
    final first = window(tester);

    await tester.drag(bar, const Offset(-300, -40));
    await tester.pumpAndSettle();
    expect(window(tester).size, first.size);
    expect(window(tester).left, lessThan(first.left - 200));

    final moved = window(tester);
    await tester.drag(corner, const Offset(120, -100));
    await tester.pumpAndSettle();
    expect(window(tester).topLeft, moved.topLeft);
    expect(window(tester).width, greaterThan(moved.width + 60));
    expect(window(tester).height, lessThan(moved.height - 60));

    await tester.drag(bar, const Offset(-5000, 5000)); // it cannot be lost
    await tester.drag(corner, const Offset(-5000, -5000));
    await tester.pumpAndSettle();
    expect(window(tester).left, 0);
    expect(window(tester).bottom, lessThanOrEqualTo(900));
    expect(window(tester).size, CoachWindow.minSize);

    await tester.tap(find.text('n=0'));
    await tester.pumpAndSettle();
    final left = window(tester);
    await tester.tap(find.byTooltip('Close the coach'));
    await tester.pumpAndSettle();
    expect(find.text('n=1'), findsNothing);
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    expect(find.text('n=1'), findsOneWidget, reason: 'the coach went on');
    expect(window(tester), left);
  });

  testWidgets('the bubble has a name and says when the coach works', (
    tester,
  ) async {
    await pump(tester, const Size(1400, 900));
    expect(find.text('Coach'), findsOneWidget);
    await pump(tester, const Size(1400, 900), busy: true);
    expect(find.text('Working'), findsOneWidget);
    expect(find.byTooltip('Open the coach: it is working'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a closed window takes no picture', (tester) async {
    late BuildContext coach;
    await pump(
      tester,
      const Size(1400, 900),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: Builder(
          builder: (context) {
            coach = context;
            return const TextField(autofocus: true);
          },
        ),
      ),
    );
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    final field = tester.getCenter(find.byType(TextField));
    expect((coachTakes(coach, field), coachTakes(coach)), (true, true));
    await tester.tap(find.byTooltip('Close the coach'));
    await tester.pumpAndSettle();
    expect((coachTakes(coach, field), coachTakes(coach)), (false, false));
  });

  testWidgets('Escape closes it and a reply meanwhile marks the bubble', (
    tester,
  ) async {
    await pump(tester, const Size(1400, 900), replies: 1);
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Open the coach'), findsOneWidget);
    await pump(tester, const Size(1400, 900), replies: 2);
    await tester.tap(find.byTooltip('Open the coach: new reply'));
    await tester.pumpAndSettle();
    expect(find.text('PRD Coach'), findsOneWidget);
  });

  testWidgets('focus goes in with it, out to the bubble, and never behind', (
    tester,
  ) async {
    final page = TextEditingController();
    addTearDown(page.dispose);
    await pump(
      tester,
      const Size(1400, 900),
      child: TextField(controller: page, autofocus: true),
    );
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pump();
    await tester.pump();
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasPrimaryFocus, isTrue);

    // Escape belongs to the input method while a word is under way.
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'ni',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byTooltip('Close the coach'), findsOneWidget);
    tester.testTextInput.updateEditingValue(const TextEditingValue(text: '你'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump();
    expect(find.byTooltip('Close the coach'), findsNothing);

    bool onBubble() => find
        .descendant(
          of: find.byType(CoachBubble),
          matching: find.byWidget(
            FocusManager.instance.primaryFocus!.context!.widget,
          ),
        )
        .evaluate()
        .isNotEmpty;
    expect(onBubble(), isTrue);
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(field.focusNode.hasFocus, isFalse);
    }

    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pump();
    await tester.pump();
    expect(
      field.focusNode.hasPrimaryFocus,
      isTrue,
      reason: 'back where it was',
    );
  });

  testWidgets('Tab leaves the window for the page', (tester) async {
    await pump(tester, const Size(1400, 900), beside: true);
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    final reached = <String>{};
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final at = FocusManager.instance.primaryFocus!.context!;
      reached.add(
        at.findAncestorWidgetOfExactType<CoachWindow>() == null
            ? 'page'
            : 'window',
      );
    }
    expect(reached, {'page', 'window'});
  });

  testWidgets('a slip on a button is not a drag', (tester) async {
    await pump(tester, const Size(1400, 900));
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    final before = window(tester);
    await tester.drag(
      find.byTooltip('Close the coach'),
      const Offset(-200, -50),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(window(tester), before);
  });

  testWidgets('a phone gets the whole width, and smaller screens the rest', (
    tester,
  ) async {
    await pump(tester, const Size(390, 800));
    await tester.tap(find.byTooltip('Open the coach'));
    await tester.pumpAndSettle();
    expect(window(tester).width, 390);
    expect(corner, findsNothing);
    await pump(tester, const Size(800, 420)); // the same window, now squeezed
    expect(window(tester).bottom, lessThanOrEqualTo(420));
    expect(tester.takeException(), isNull);
  });
}
