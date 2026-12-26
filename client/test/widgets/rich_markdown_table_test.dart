import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/widgets/rich_markdown.dart';
import 'package:provider/provider.dart';

Future<void> _show(WidgetTester tester, String text) async {
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Appearance(locale: 'en-US'),
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 388, // the coach's window
            child: SingleChildScrollView(
              child: RichMarkdown(text, style: const TextStyle(fontSize: 17.5)),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('three columns of sentences fit the window', (tester) async {
    await _show(
      tester,
      '| Product | Price | Link |\n|---|---|---|\n'
      '| A loyalty card, built for cafes and bakeries in the UK '
      '| £39 per shop and month, then £15 for each more '
      '| the page with all the prices |',
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Table)).width, lessThanOrEqualTo(388));
  });

  testWidgets('a wider one shows its scrollbar at once', (tester) async {
    final row = List.filled(6, 'a longer cell').join(' | ');
    await _show(tester, '| $row |\n|${' --- |' * 6}\n| $row |');
    expect(tester.getSize(find.byType(Table)).width, greaterThan(388));
    final bar = tester.widget<Scrollbar>(find.byType(Scrollbar));
    expect(bar.thumbVisibility, isTrue);
  });
}
