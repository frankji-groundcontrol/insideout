import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/coach_column.dart';

import 'coach_agent_harness.dart';

final _long = [
  for (var i = 0; i < 20; i++) ...[
    chat('user', 'Question $i'),
    chat('assistant', 'Answer $i\n\nand more\n\nand more\n\nand more'),
  ],
];

Map<String, dynamic> _activity(String? what, [String? section]) => {
  'type': 'activity',
  'what': what,
  'section': ?section,
};

void main() {
  testWidgets('a long chat opens at the last question', (tester) async {
    final page = AgentPage(shown: _long);
    await page.open(tester);
    expect(tester.getTopLeft(find.text('Question 19')).dy, lessThan(80));
    expect(find.text('Question 18'), findsNothing);
  });

  testWidgets('text above does not move while a reply grows', (tester) async {
    final page = AgentPage(shown: _long);
    await page.open(tester);
    await typeAndSend(tester, 'And now?');
    final asked = tester.getTopLeft(find.text('And now?'));
    expect(asked.dy, lessThan(80), reason: 'a send goes to the new question');
    await page.say(tester, [
      {'type': 'delta', 'text': 'Line\n\n' * 60},
    ]);
    expect(tester.getTopLeft(find.text('And now?')), asked);

    await tester.drag(find.text('And now?'), const Offset(0, 300));
    await tester.pumpAndSettle();
    final read = tester.getTopLeft(find.text('Question 19'));
    await page.say(tester, [
      {'type': 'delta', 'text': 'Line\n\n' * 60},
    ]);
    expect(tester.getTopLeft(find.text('Question 19')), read);
  });

  testWidgets('a chat that holds only the idea offers a start', (tester) async {
    final page = AgentPage(shown: [chat('user', 'A shared grocery list')]);
    await page.open(tester);
    expect(find.text('A shared grocery list'), findsOneWidget);
    expect(
      find.text('I can see your idea. Shall we start from it?'),
      findsOneWidget,
    );
    expect(find.text('Send again'), findsNothing);
    await tester.enterText(find.byType(TextField), 'my own words');
    await tester.tap(find.text('Start from my idea'));
    await tester.pumpAndSettle();
    expect(page.worker.prompts, ['Start from my idea']);
    expect(composer(tester).text, 'my own words');

    await page.say(tester, [
      {'type': 'message', 'text': 'Families.'},
      {'type': 'done'},
    ]);
    expect(find.textContaining('I can see your idea'), findsNothing);
    expect(find.text('Start from my idea'), findsOneWidget, reason: 'as sent');
  });

  testWidgets('the working line says what the coach does, in words', (
    tester,
  ) async {
    final page = AgentPage();
    await page.open(tester);
    await typeAndSend(tester, 'Hello');
    expect(find.text('Thinking...'), findsOneWidget);
    for (final (what, section, words) in const [
      ('prd', null, 'Reading this PRD'),
      ('find', null, 'Looking through your other PRDs'),
      ('write', 'goals', 'Writing Goals & Success Metrics'),
      (null, null, 'Thinking...'),
      ('chat', null, 'Looking back at your chats'),
      ('write', 'nonsense', 'Thinking...'),
      ('frobnicate', null, 'Thinking...'),
    ]) {
      await page.say(tester, [_activity(what, section)]);
      expect(find.text(words), findsOneWidget, reason: '$what $section');
    }
    await page.say(tester, [
      _activity('read'),
      {'type': 'done'},
    ]);
    expect(find.text('Looking through your other PRDs'), findsNothing);
  });

  testWidgets('a change is named and can be undone once, when idle', (
    tester,
  ) async {
    List<ChatMessage> said({bool undone = false}) => [
      chat('user', 'Write the goals'),
      // Nothing was said with it.
      chat(
        'assistant',
        '',
        changes: [PrdWrite(id: 'w1', section: 'goals', undone: undone)],
      ),
    ];
    final undos = <String>[];
    var gate = Completer<void>();
    late final AgentPage page;
    page = AgentPage(
      shown: said(),
      undo: (id) {
        undos.add(id);
        return gate.future;
      },
    );
    await page.open(tester);
    expect(find.text('Changed: Goals & Success Metrics'), findsOneWidget);

    await typeAndSend(tester, 'Hm');
    await tester.drag(find.text('Hm'), const Offset(0, 200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'), warnIfMissed: false);
    expect(undos, isEmpty, reason: 'the coach is busy');
    page.stored = said();
    await page.say(tester, [
      {'type': 'done'},
    ]);

    await tester.tap(find.text('Undo'));
    await tester.pump();
    await tester.tap(find.text('Undo'), warnIfMissed: false);
    expect(undos, ['w1']);
    gate.complete();
    page.stored = said(undone: true);
    await page.say(tester, [
      {'type': 'done'}, // the page reads the chat again
    ]);
    expect(find.text('Undo'), findsNothing);
    expect(find.text('Undone'), findsOneWidget);
  });

  testWidgets('an undo that is refused says why, above the reply box', (
    tester,
  ) async {
    const write = PrdWrite(id: 'w1', section: 'goals');
    final page = AgentPage(
      shown: [
        chat('user', 'Go'),
        chat('assistant', 'Done.', changes: [write]),
      ],
      undo: (_) async =>
          throw ApiException('x', status: 409, code: 'section_changed'),
    );
    await page.open(tester);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    final notice = find.text('Not undone. You changed this section since.');
    expect(notice, findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(
      tester.getBottomLeft(notice).dy,
      lessThan(tester.getTopLeft(find.byType(TextField)).dy),
    );
    await typeAndSend(tester, 'Fine');
    expect(notice, findsNothing);
  });

  testWidgets('the words behind a line can be looked at', (tester) async {
    const proof = LineProof(
      line: '- Under five gaps a month',
      quote: 'five gaps at most',
      from: 'you',
    );
    final page = AgentPage(
      shown: [
        chat(
          'assistant',
          'Done.',
          changes: const [
            PrdWrite(id: 'w1', section: 'goals', proof: [proof]),
            PrdWrite(id: 'w2', section: 'users'),
          ],
        ),
      ],
    );
    await page.open(tester);
    expect(find.textContaining('five gaps at most'), findsNothing);
    await tester.tap(find.text('Your words')); // only where there are any
    await tester.pumpAndSettle();
    expect(find.text('Under five gaps a month'), findsOneWidget);
    expect(find.text('You said: “five gaps at most”'), findsOneWidget);
    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
    expect(find.textContaining('five gaps at most'), findsNothing);
  });

  testWidgets('without an undo the change is only named', (tester) async {
    final page = AgentPage(
      shown: [
        chat(
          'assistant',
          'Done.',
          changes: const [PrdWrite(id: 'w1', section: 'goals')],
        ),
      ],
    );
    await page.open(tester, locale: 'zh-CN');
    expect(find.textContaining('已修改：'), findsOneWidget);
    expect(find.widgetWithText(CoachPrompt, '撤销'), findsNothing);
  });
}
