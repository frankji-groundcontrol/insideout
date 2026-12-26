import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/prd/export_page.dart';
import 'package:insideout/features/prd/print_preview_text.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

void main() {
  test('preview keeps list and table text distinct and decodes once', () {
    const body = '''
<!DOCTYPE html><html lang="zh-CN">
<head><title>hidden</title><style>body{width:80%}</style></head>
<body>
<h1>组 &amp; 团队</h1>
<ul><li><strong>甲</strong></li><li>乙</li></ul>
<table><tr><th>Plan</th><th>Goal</th></tr>
<tr><td>First</td><td>Second</td></tr></table>
<p>Code <code>&lt;tag&gt; &amp;lt; &#39; &#34;</code></p>
</body></html>''';
    final text = printPreviewText(body);
    expect(text, startsWith('组 & 团队'));
    expect(text, contains('• 甲\n• 乙'));
    expect(text, contains('Plan\tGoal\nFirst\tSecond'));
    expect(text, endsWith("Code <tag> &lt; ' \""));
  });

  testWidgets('a late Markdown response cannot become a Print preview', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final markdown = Completer<String>();
    final print = Completer<String>();
    Future<void> start(String format, Completer<String> result) async {
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => Appearance(locale: 'en-US'),
          child: MaterialApp(
            home: Scaffold(
              body: ExportPreview(
                key: ValueKey(format),
                prdId: 'draft',
                format: format,
                generate: () => result.future,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Generate preview'));
      await tester.pump();
    }

    await start('markdown', markdown);
    await start('print', print);
    print.complete('<h1>Print copy</h1>');
    await tester.pumpAndSettle();
    markdown.complete('# Stale document');
    await tester.pumpAndSettle();
    expect(find.text('Print copy'), findsOneWidget);
    expect(find.text('Print / Save as PDF'), findsOneWidget);
    expect(tester.getSize(find.text('Full document')).height, lessThan(50));
    expect(find.textContaining('Stale document'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
