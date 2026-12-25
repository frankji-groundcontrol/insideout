import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/widgets/diagram/diagram_kinds.dart';
import 'package:insideout/widgets/diagram/diagram_scene.dart';

import 'diagram_samples.dart';

DiagramScene? _build(String source, {bool dark = false}) => buildDiagram(
  source,
  DiagramStyle(
    palette: dark ? Cobalt.dark : Cobalt.light,
    dark: dark,
    font: const TextStyle(),
  ),
);

void _paint(DiagramScene scene) {
  final recorder = ui.PictureRecorder();
  scene.paint(Canvas(recorder));
  recorder.endRecording().dispose();
}

void _expectApart(List<Rect> nodes) {
  for (final (i, a) in nodes.indexed) {
    for (final b in nodes.skip(i + 1)) {
      expect(a.deflate(0.1).overlaps(b), isFalse, reason: '$a and $b');
    }
  }
}

/// Links [count] boxes in a ring, with chords across it.
String _ring(int count) => [
  'graph TD',
  for (var i = 0; i < count; i++) ...[
    'N$i[Node $i] -->|step| N${(i + 1) % count}',
    'N$i --> N${i * 7 % count}',
  ],
].join('\n');

void main() {
  for (final MapEntry(key: name, value: source) in diagramSamples.entries) {
    for (final dark in [false, true]) {
      testWidgets('$name is drawn ${dark ? 'dark' : 'light'}', (_) async {
        final scene = _build(source, dark: dark)!;
        addTearDown(scene.dispose);
        expect(scene.size.shortestSide, greaterThan(40));
        expect(scene.description, isNotEmpty);
        _expectApart(scene.nodes);
        for (final node in scene.nodes) {
          expect((Offset.zero & scene.size).contains(node.center), isTrue);
        }
        _paint(scene);
      });
    }
  }

  testWidgets('says what it holds', (_) async {
    String says(String source) => _build(source)!.description;
    expect(says('graph TD\nA[老师] -->|写| B[笔记]'), '老师; 笔记; 老师 → 笔记: 写');
    expect(says('pie\n"A" : 3\n"B" : 1'), 'A 75%; B 25%');
    expect(says('sequenceDiagram\nA->>B: hi'), 'A; B; A → B: hi');
    expect(says('xychart-beta\nx-axis [a, b]\nbar [1, 2]'), 'bar: a 1, b 2');
  });

  testWidgets('a long Chinese label wraps', (_) async {
    final scene = _build('graph TD\nA[${'课堂观察记录' * 12}]')!;
    addTearDown(scene.dispose);
    expect(scene.nodes.single.width, lessThan(240));
    expect(scene.nodes.single.height, greaterThan(60));
  });

  testWidgets('a group holds its own nodes and nothing else', (_) async {
    final scene = _build(
      'graph TD\nsubgraph one\nA-->B\nend\nsubgraph two\nC\nend\n'
      'A-->C\nC-->A\nX-->B\none-->X2',
    )!;
    addTearDown(scene.dispose);
    expect(scene.nodes, hasLength(5));
    _expectApart(scene.nodes);
  });

  testWidgets('large and tangled graphs are drawn in good time', (_) async {
    final watch = Stopwatch()..start();
    for (final source in [
      _ring(60),
      'graph LR\n${[for (var i = 0; i < 199; i++) 'N$i --> N${i + 1}'].join('\n')}',
      'graph TD\n${[for (var i = 0; i < 200; i++) 'N$i[Loose $i]'].join('\n')}',
      'graph TD\n${[
        for (var i = 0; i < 19; i++) [for (var j = 20; j < 39; j++) 'A$i --> B$j'].join('\n'),
      ].join('\n')}',
      'graph TD\n${[for (var i = 0; i < 100; i++) 'subgraph g$i'].join('\n')}\nA-->B\n${List.filled(100, 'end').join('\n')}\nB-->C',
    ]) {
      final scene = _build(source)!;
      _expectApart(scene.nodes);
      _paint(scene);
      scene.dispose();
    }
    // Drawn or given up, but soon.
    _build(_ring(130))?.dispose();
    expect(watch.elapsed, lessThan(const Duration(seconds: 15)));
  });

  testWidgets('what is broken, unknown or too large is not drawn', (_) async {
    for (final source in [
      '',
      '---',
      'hello',
      'gitGraph\n commit',
      'graph TD',
      'graph TD\nA -->',
      'graph TD\nA["open --> B',
      'graph TD\nsubgraph x\nA-->B',
      'graph TD\nend',
      'pie\n"A" : x',
      'pie\n"A" : 0',
      'pie',
      'sequenceDiagram',
      'sequenceDiagram\nloop x\nA->>B: hi',
      'sequenceDiagram\nelse x\nend',
      'stateDiagram-v2\nstate A {\nB --> C',
      'xychart-beta\nbar [1, two]',
      'xychart-beta\nbar []',
      'gantt\nBuild :after nothing, 3d',
      'gantt\nBuild :2026-13-99, 3d',
      'timeline',
      'mindmap',
      'quadrantChart\nA: [3, 4]',
      'erDiagram\nA ||--o{',
      'classDiagram\nclass A {',
      'graph TD\n${[for (var i = 0; i < 300; i++) 'N$i'].join('\n')}',
      'graph TD\n${'A-->B\n' * 500}',
      'graph TD\n${'A-->B\n' * 5000}',
      'graph TD\n${[for (var i = 0; i < 30; i++) 'A$i'].join(' & ')} --> '
          '${[for (var i = 0; i < 30; i++) 'B$i'].join(' & ')}',
      'mindmap\n${[for (var i = 0; i < 300; i++) '${' ' * i}n'].join('\n')}',
    ]) {
      final head = source.substring(0, source.length.clamp(0, 60));
      expect(_build(source), isNull, reason: head);
    }
  });

  testWidgets('no half-written text throws or hangs', (_) async {
    final watch = Stopwatch()..start();
    for (final source in diagramSamples.values) {
      for (var i = 0; i < source.length; i += 3) {
        _build(source.substring(0, i))?.dispose();
        // And with a piece missing from the middle.
        _build(
          source.replaceRange(i, (i + 9).clamp(0, source.length), ''),
        )?.dispose();
      }
    }
    for (final run in [
      ' ',
      '-',
      '(',
      '[',
      '"',
      '~',
      ':',
      ';',
      '=',
      '<',
      'a ',
      '-.',
      '"a" ',
      '#a;',
      '\n  a',
    ]) {
      for (final kind in [
        'graph TD',
        'stateDiagram-v2',
        'classDiagram',
        'erDiagram',
        'sequenceDiagram',
        'pie',
        'xychart-beta',
        'gantt',
        'timeline',
        'mindmap',
        'quadrantChart',
      ]) {
        final one = Stopwatch()..start();
        _build('$kind\nA${run * (19000 ~/ run.length)}B')?.dispose();
        expect(
          one.elapsed,
          lessThan(const Duration(seconds: 3)),
          reason: '$kind $run',
        );
      }
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 60)));
  });
}
