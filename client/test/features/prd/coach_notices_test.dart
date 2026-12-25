import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/features/prd/coach_chat.dart';
import 'package:insideout/features/prd/coach_column.dart';
import 'package:insideout/session/appearance.dart';
import 'package:provider/provider.dart';

void main() {
  Future<void> pump(WidgetTester tester, int retry) => tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => Appearance(locale: 'en-US'),
      child: MaterialApp(
        home: Scaffold(
          body: CoachNotices(
            error: ApiException('slow down', status: 429),
            retry: retry,
          ),
        ),
      ),
    ),
  );

  testWidgets('the daily limit is one notice, a short wait two', (
    tester,
  ) async {
    await pump(tester, 13 * 3600);
    expect(find.byType(CoachNotice), findsOneWidget);
    expect(find.textContaining('daily AI limit'), findsOneWidget);
    await pump(tester, 30);
    expect(find.byType(CoachNotice), findsNWidgets(2));
  });
}
