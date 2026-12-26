import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/prd/text_diff.dart';

/// Each block as its sign and its text, the changed words in brackets.
List<String> _show(String before, String after) => [
  for (final b in diffText(before, after).blocks)
    '${const {DiffKind.same: '=', DiffKind.removed: '-', DiffKind.added: '+'}[b.kind]}'
        '${b.parts.map((p) => p.marked ? '[${p.text}]' : p.text).join()}',
];

void main() {
  test('marks the words that changed and leaves the lines around them', () {
    expect(
      _show(
        'Title\nShip it in May to all users\nEnd',
        'Title\nShip it in June to all users\nEnd',
      ),
      [
        '=Title',
        '-Ship it in [May] to all users',
        '+Ship it in [June] to all users',
        '=End',
      ],
    );
  });

  test('a Chinese character is a word', () {
    expect(_show('离线小票在五月发布', '离线小票在六月发布'), ['-离线小票在[五]月发布', '+离线小票在[六]月发布']);
  });

  test('an added line, a removed line and an empty text', () {
    expect(_show('a\nc', 'a\nb\nc'), ['=a', '+[b]', '=c']);
    expect(_show('a\nb\nc', 'a\nc'), ['=a', '-[b]', '=c']);
    expect(_show('', 'new'), ['+[new]']);
    expect(_show('old', ''), ['-[old]']);
    expect(_show('same', 'same'), ['=same']);
  });

  test('a line put in front of a changed one keeps its words apart', () {
    expect(_show('Pay with card only', 'Totally new.\nPay with card or cash'), [
      '-Pay with card [only]',
      '+[Totally new.\n]Pay with card [or cash]',
    ]);
  });

  test('text with nothing in common is marked whole', () {
    expect(_show('one two three', 'uno due tre'), [
      '-[one two three]',
      '+[uno due tre]',
    ]);
  });

  test('both texts can be put together again from the blocks', () {
    const before = 'a\n\nb c d\n\ne\nf', after = 'x\n\nb C d\n\nf\ng';
    String side(DiffKind other) => diffText(
      before,
      after,
    ).blocks.where((b) => b.kind != other).map((b) => b.text).join('\n');
    expect(side(DiffKind.added), before);
    expect(side(DiffKind.removed), after);
  });

  test('a text too long to compare is quick, and says so', () {
    final watch = Stopwatch()..start();
    final lines = diffText(
      [for (var i = 0; i < 5000; i++) 'a$i'].join('\n'),
      [for (var i = 0; i < 5000; i++) 'b$i'].join('\n'),
    );
    final words = diffText('字词' * 5000, '词句' * 5000);
    final blocks = diffText(
      [for (var i = 0; i < 1000; i++) i.isEven ? '$i' : 'a$i'].join('\n'),
      [for (var i = 0; i < 1000; i++) i.isEven ? '$i' : 'b$i'].join('\n'),
    );
    for (final diff in [lines, words, blocks]) {
      expect(diff.rough, isTrue);
      expect(diff.blocks, hasLength(2));
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });
}
