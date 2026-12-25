import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/widgets/diagram/diagram_source.dart';
import 'package:insideout/widgets/diagram/gantt_parser.dart';
import 'package:insideout/widgets/diagram/graph_model.dart' show EdgeHead;
import 'package:insideout/widgets/diagram/mindmap_diagram.dart';
import 'package:insideout/widgets/diagram/pie_diagram.dart';
import 'package:insideout/widgets/diagram/quadrant_diagram.dart';
import 'package:insideout/widgets/diagram/sequence_parser.dart';
import 'package:insideout/widgets/diagram/timeline_diagram.dart';
import 'package:insideout/widgets/diagram/xychart_parser.dart';

DiagramSource _read(String source) => DiagramSource.read(source);

void main() {
  test('front matter, init blocks and comments come off', () {
    final source = _read(
      '---\ntitle: 标题\nconfig:\n  theme: dark\n---\n'
      '%%{init: {\n"theme": "base"}}%%\n%% note\npie showData\n\n"A" : 1',
    );
    expect((source.kind, source.rest, source.title), ('pie', 'showData', '标题'));
    expect(source.lines, ['"A" : 1']);
  });

  test('pie', () {
    final pie = parsePie(_read('pie title Two: parts\n"A: x" : 1.5\n"B" : 3'));
    expect(pie.title, 'Two: parts');
    expect(pie.showData, isFalse);
    expect(pie.slices, [('A: x', 1.5), ('B', 3.0)]);
  });

  test('sequence', () {
    final d = parseSequence(
      _read('''
sequenceDiagram
  participant B as Go API
  actor A
  A->>+B: one; B-->>-A: two
  A-xB: lost
  B->>B: self
  activate B
  Note over A,B: both
  alt yes
    A->B: plain
  else no
    A-)B: async
  end
  rect rgb(1, 2, 3)
    B<<->>A: both ways
  end
'''),
    );
    expect(d.actors.map((a) => (a.label, a.person)), [
      ('Go API', false),
      ('A', true),
    ]);
    final said = d.steps.whereType<SequenceMessage>().toList();
    expect(said.map((m) => (m.from, m.to, m.text, m.dashed)), [
      (1, 0, 'one', false),
      (0, 1, 'two', true),
      (1, 0, 'lost', false),
      (0, 0, 'self', false),
      (1, 0, 'plain', false),
      (1, 0, 'async', false),
      (0, 1, 'both ways', false),
    ]);
    expect(said[2].head, EdgeHead.cross);
    expect(said[4].head, EdgeHead.none);
    expect(said[6].both, isTrue);
    expect(d.steps.whereType<FrameSplit>().single.text, 'no');
    expect(d.steps.whereType<FrameEnd>(), hasLength(2));
  });

  test('xychart', () {
    final c = parseXyChart(
      _read(
        'xychart-beta\ntitle "T"\nx-axis "学校" [a, "b, c"]\n'
        'y-axis Yuan -5 --> 1e2\nbar "One" [+1.5, -2]\nline [.5, 3]',
      ),
    );
    expect((c.title, c.xTitle, c.yTitle), ('T', '学校', 'Yuan'));
    expect(c.categories, ['a', 'b, c']);
    expect(c.yRange, (-5.0, 100.0));
    expect(c.series.map((s) => (s.name, s.bar)), [('One', true), ('', false)]);
    expect(c.series.first.values, [1.5, -2]);
    final range = parseXyChart(
      _read('xychart-beta\nx-axis 0 --> 10\nline [1, 2, 3]'),
    );
    expect([for (var i = 0; i < 3; i++) range.at(i)], ['0', '5', '10']);
  });

  test('numbers and ticks read cleanly', () {
    expect(
      [
        0,
        -0.0,
        1234,
        0.25,
        12500,
        -3e6,
        100,
        1000.5,
      ].map((n) => formatNumber(n.toDouble())),
      [
        '0', '0', '1,234', '0.25', '12.5K', '-3M', '100', '1,000.5', //
      ],
    );
    expect(axisTicks(-10, 50), [-20, 0, 20, 40, 60]);
    expect(axisTicks(0, 0), [0, 0.2]);
  });

  test('gantt', () {
    final g = parseGantt(
      _read('''
gantt
  title Plan
  dateFormat DD/MM/YYYY
  excludes weekends
  axisFormat %d
  section S
  Meet at 10:30 :done, a, 02/01/2026, 1d
  Next :crit, active, b, after a, 2d
  Then : 1w
  Point :milestone, 09/01/2026, 0d
  Until : c, 01/01/2026, 08/01/2026
'''),
    );
    String days(GanttTask t) => [
      t.start,
      t.end,
    ].map((d) => d.toIso8601String().substring(5, 10)).join(' ');
    expect(g.tasks.map((t) => (t.name, days(t))), [
      ('Meet at 10:30', '01-02 01-03'),
      // Over the weekend of the 3rd.
      ('Next', '01-03 01-07'),
      ('Then', '01-07 01-16'),
      ('Point', '01-09 01-09'),
      ('Until', '01-01 01-08'),
    ]);
    expect(g.tasks[1].marks, {'crit', 'active'});
    expect(g.tasks[1].section, 'S');
  });

  test('timeline', () {
    final t = parseTimeline(
      _read(
        'timeline\ntitle T\nsection S\n2024 : a at 09:30 : b\n     : c\n2025 : d',
      ),
    );
    expect(t.title, 'T');
    expect(t.periods.map((p) => (p.section, p.name, p.events.join('|'))), [
      ('S', '2024', 'a at 09:30|b|c'),
      (null, '2025', 'd'),
    ]);
  });

  test('mindmap', () {
    String tree(MindNode n) =>
        '${n.label}${n.children.isEmpty ? '' : '(${n.children.map(tree).join(' ')})'}';
    expect(
      tree(
        parseMindmap(
          _read(
            'mindmap\n  root((中心))\n    A\n      id[a one]\n    B::icon(x)\n    ::icon(y)\n      b',
          ),
        ),
      ),
      '中心(A(a one) B(b))',
    );
    // Lines no deeper than the root still belong to it.
    expect(tree(parseMindmap(_read('mindmap\nR\nA\n  a\nB'))), 'R(A(a) B)');
  });

  test('quadrant', () {
    final q = parseQuadrant(
      _read(
        'quadrantChart\nx-axis Low --> High\ny-axis Reach\nquadrant-2 Do now\n离线: [0.3, 1] radius: 5',
      ),
    );
    expect((q.x, q.y), (('Low', 'High'), ('Reach', '')));
    expect(q.names, ['', 'Do now', '', '']);
    expect(q.points, [('离线', const Offset(0.3, 1))]);
  });
}
