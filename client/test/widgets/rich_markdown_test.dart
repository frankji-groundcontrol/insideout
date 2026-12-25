import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/theme/block_focus.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:insideout/widgets/diagram/diagram_view.dart';
import 'package:insideout/widgets/rich_markdown.dart';
import 'package:insideout/widgets/rich_markdown_inline.dart';
import 'package:provider/provider.dart';

const _sample =
    '# Goals\n\nTeachers get **offline** notes, _fast_ and ~~late~~.\n\n'
    '1. First\n2. Second\n   - Nested\n\n     more\n\n- [x] Done\n- [ ] Open\n\n'
    '> Quoted\n> - in it\n\n'
    '| School | Budget |\n| --- | ---: |\n| **枫树中学** | 3900 |\n\n'
    '```js\nconst a = 1;\n```\n\nInline `code` and \$x^2\$.\n\n---\n\n'
    '[site](https://example.com) ![p](https://example.com/a.png)\n\nEnd[^1]\n\n'
    '[^1]: A note.';

Future<void> _show(
  WidgetTester tester,
  String text, {
  Brightness brightness = Brightness.light,
  Widget Function(Widget child)? around,
}) async {
  final palette = brightness == Brightness.light ? Cobalt.light : Cobalt.dark;
  final markdown = RichMarkdown(
    text,
    style: TextStyle(fontSize: 17.5, color: palette.fgPrimary),
  );
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Appearance(locale: 'en-US'),
      child: MaterialApp(
        theme: cobaltTheme(palette, brightness: brightness),
        home: Scaffold(
          body: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: around?.call(markdown) ?? markdown,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Finder _says(String text) => find.textContaining(text, findRichText: true);

/// The style [text] is painted in, with what it inherits.
TextStyle _styleOf(WidgetTester tester, String text) {
  TextStyle? found;
  void visit(InlineSpan span, TextStyle inherited) {
    final style = inherited.merge(span.style);
    if (span is! TextSpan) return;
    if (span.text == text) found = style;
    for (final child in span.children ?? const <InlineSpan>[]) {
      visit(child, style);
    }
  }

  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    visit(rich.text, const TextStyle());
  }
  return found!;
}

void main() {
  String? copied;
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.setData'
          ? copied = (call.arguments as Map)['text'] as String
          : null,
    );
  });

  for (final brightness in Brightness.values) {
    final palette = brightness == Brightness.light ? Cobalt.light : Cobalt.dark;

    testWidgets('shows styled, without its marks (${brightness.name})', (
      tester,
    ) async {
      await _show(tester, _sample, brightness: brightness);
      expect(tester.takeException(), isNull);
      for (final text in [
        ...['Goals', 'offline', 'First', '2.', 'Nested', 'more', 'Quoted'],
        ...['枫树中学', '3900', 'const a = 1;', r'$x^2$', 'End[1]', 'A note.'],
      ]) {
        expect(_says(text), findsWidgets, reason: text);
      }
      for (final mark in ['**', '# G', '| -', '```', '~~', '[x]', '> ', '↩']) {
        expect(_says(mark), findsNothing, reason: mark);
      }
      expect(find.byIcon(Icons.check_box), findsOneWidget);
      expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
      expect(find.byType(Divider), findsOneWidget);

      expect(_styleOf(tester, 'Goals').fontSize, 17.5 * 1.35);
      expect(_styleOf(tester, 'offline').fontWeight, FontWeight.w700);
      expect(_styleOf(tester, 'fast').fontStyle, FontStyle.italic);
      expect(_styleOf(tester, 'late').decoration, TextDecoration.lineThrough);
      expect(_styleOf(tester, 'code').fontFamily, 'monospace');
      expect(_styleOf(tester, 'code').backgroundColor, isNotNull);
      expect(_styleOf(tester, 'site').color, palette.fgBrand);
      expect(_styleOf(tester, 'site').decorationColor, palette.fgBrand);
      expect(_styleOf(tester, 'late').decorationColor, palette.fgPrimary);
      expect(_styleOf(tester, 'School').fontWeight, FontWeight.w700);
      expect(_styleOf(tester, 'const a = 1;').color, palette.fgPrimary);
      final table = tester.widget<Table>(find.byType(Table));
      expect(table.border!.top.color, palette.strokeSubtle);
      final cells = tester.widgetList<MarkdownInline>(
        find.descendant(
          of: find.byType(Table),
          matching: find.byType(MarkdownInline),
        ),
      );
      expect(cells.last.textAlign, TextAlign.right);
    });
  }

  testWidgets('half-written text never throws, at any length', (tester) async {
    for (var end = 0; end <= _sample.length; end++) {
      await _show(tester, _sample.substring(0, end));
      expect(tester.takeException(), isNull, reason: '$end');
    }
  });

  testWidgets('hostile and very long text neither throws nor hangs', (
    tester,
  ) async {
    final wide = '|a' * 1000;
    for (final text in [
      '> ' * 10000,
      '>' * 10000,
      '- ' * 10000,
      '${'  ' * 10}- a\n' * 50,
      [for (var i = 0; i < 100; i++) '${'  ' * i}- item $i'].join('\n'),
      '*a ' * 10000,
      '**a *b ' * 3000 + '* **' * 3000,
      '[' * 10000,
      '![a](' * 3000,
      '`' * 10001,
      '<' * 10000,
      '$wide\n${'|-' * 1000}\n${'a\n' * 1000}',
      '99999999999. a',
      '# \n\n- \n\n>\n\n1.\n\n\u0000\r\n\t\t|\n|-|\n\n```',
    ]) {
      await _show(tester, text);
      final name = text.substring(0, text.length.clamp(0, 12));
      expect(tester.takeException(), isNull, reason: name);
    }
    await _show(tester, '${'word **bold** ' * 2500}\n\nEnd');
    expect(tester.takeException(), isNull);
    expect(_says('**'), findsNothing);
  });

  testWidgets('the same text is parsed once', (tester) async {
    List<Object> nodes() =>
        tester.widget<MarkdownInline>(find.byType(MarkdownInline)).nodes;
    await _show(tester, 'one [a](https://example.com)');
    final first = nodes();
    await _show(
      tester,
      'one [a](https://example.com)',
      brightness: Brightness.dark,
    );
    expect(nodes(), same(first));
    await _show(tester, 'two');
    expect(_says('two'), findsOneWidget);
  });

  testWidgets('entities decode once, HTML stays text, lines break', (
    tester,
  ) async {
    await _show(
      tester,
      'a &lt;b&gt; &amp;lt; &copy; <b>x</b>\n\n`&amp;`\n\n<div>block</div>\n\n'
      '```\n&lt;\n```\n\none\ntwo  \nthree\\\nfour',
    );
    expect(_says('one\ntwo\nthree\nfour'), findsOneWidget);
    expect(_says('a <b> &lt; © <b>x</b>'), findsOneWidget);
    expect(_says('&amp;'), findsOneWidget);
    expect(_says('<div>block</div>'), findsOneWidget);
    expect(find.text('&lt;'), findsOneWidget);
  });

  testWidgets('a picture in the text is a link, never fetched', (tester) async {
    await _show(
      tester,
      'x ![s](https://evil.example/a.png) <img src="https://evil.example/b.png">'
      ' [![t](https://evil.example/c.png)](https://example.com)'
      ' ![inline](data:image/png;base64,AAAA)',
    );
    expect(find.byType(Image), findsNothing);
    expect(
      _styleOf(tester, 'https://evil.example/a.png').decoration,
      TextDecoration.underline,
    );
    expect(_says('https://evil.example/c.png'), findsOneWidget);
    expect(_says('inline'), findsOneWidget);
    expect(_says('base64'), findsNothing);
  });

  testWidgets('a link that cannot open here is copied; others are no link', (
    tester,
  ) async {
    await _show(
      tester,
      '[web](https://example.com/a?b=1&c=2)\n\n[**mail**](mailto:a@example.com)'
      '\n\n[script](javascript:alert(1)) [file](file:///etc) [local](/prd/1)',
    );
    await tester.tapOnText(find.textRange.ofSubstring('web'));
    await tester.pump();
    expect(find.text('Link copied'), findsOneWidget);
    expect(copied, 'https://example.com/a?b=1&c=2');
    await tester.tapOnText(find.textRange.ofSubstring('mail'));
    expect(copied, 'mailto:a@example.com');
    for (final text in ['script', 'file', 'local']) {
      expect(
        _styleOf(tester, text).decoration,
        isNot(TextDecoration.underline),
        reason: text,
      );
      expect(find.textRange.ofSubstring(text), findsOneWidget);
    }
  });

  testWidgets('code copies whole and scrolls sideways', (tester) async {
    final line = 'long ' * 100;
    await _show(tester, '```\n$line\n  two\n```');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Copy'));
    expect(copied, '$line\n  two');
    await tester.dragFrom(
      tester.getTopLeft(_says('two')) + const Offset(9, 9),
      const Offset(-200, 0),
    );
    await tester.pump();
    expect(tester.getTopLeft(_says('two')).dx, isNegative);
  });

  testWidgets('a wide table scrolls sideways in a narrow window', (
    tester,
  ) async {
    final row = List.filled(9, 'a longer cell').join(' | ');
    await _show(tester, '| $row |\n|${' --- |' * 9}\n| $row |');
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Table)).width, greaterThan(380));
    await tester.dragFrom(
      tester.getTopLeft(find.byType(Table)) + const Offset(300, 10),
      const Offset(-200, 0),
    );
    await tester.pump();
    expect(tester.getTopLeft(find.byType(Table)).dx, isNegative);
  });

  testWidgets('only a finished mermaid block is a diagram', (tester) async {
    Future<void> check(String text, Matcher diagrams) async {
      await _show(tester, text);
      expect(find.byType(DiagramView), diagrams, reason: text);
      expect(tester.takeException(), isNull, reason: text);
    }

    const source = 'flowchart TD\n  A --> B';
    for (final text in [
      '```Mermaid\n$source\n```\n\nAfter',
      '~~~~mermaid\n$source\n~~~~',
      '- item\n\n  ```mermaid\n  flowchart TD\n    A --> B\n  ```',
    ]) {
      await check(text, findsOneWidget);
    }
    for (final text in [
      '```mermaid',
      '```mermaid\n$source',
      '```mermaid\n$source\n``',
      '````mermaid\n$source\n```',
      '```js\n$source\n```',
      '```mermaid\nflowchart TD\n${'  A --> B\n' * 3000}```',
    ]) {
      await check(text, findsNothing);
    }
    expect(_says('A --> B'), findsOneWidget);
  });

  testWidgets('selected text copies with its blocks on their own lines', (
    tester,
  ) async {
    await _show(tester, '# Head\n\nBody\n\n- item\n\n| a | b |\n|---|---|');
    final gesture = await tester.startGesture(
      tester.getTopLeft(_says('Head')) + const Offset(1, 5),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveTo(tester.getBottomRight(find.byType(Table)));
    await gesture.up();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(copied, 'Head\nBody\nitem\na\nb');
  });

  testWidgets('inside a block that acts on a tap, the tap reaches it', (
    tester,
  ) async {
    var taps = 0;
    await _show(
      tester,
      'words',
      around: (child) => BlockFocus(
        onActivate: () => taps++,
        child: GestureDetector(onTap: () => taps++, child: child),
      ),
    );
    await tester.tap(_says('words'));
    expect(taps, 1);
  });

  testWidgets('a screen reader gets headings, links and task states', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _show(
      tester,
      '## Goals\n\n[site](https://example.com)\n\n- [x] Done',
    );
    expect(
      tester.getSemantics(_says('Goals')),
      isSemantics(label: 'Goals', isHeader: true),
    );
    expect(
      find.semantics.byLabel('site').evaluate().single,
      isSemantics(isLink: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.byIcon(Icons.check_box)),
      isSemantics(isChecked: true, hasCheckedState: true),
    );
    expect(find.semantics.byLabel('Done'), findsOne);
    handle.dispose();
  });
}
