import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/cobalt.dart';
import 'diagram_scene.dart';
import 'graph_heads.dart';
import 'graph_model.dart' show EdgeHead;
import 'sequence_parser.dart';

const _gap = 16.0;
const _loopWidth = 36.0;

/// Draws a sequence diagram: lifelines side by side, steps from the top down.
void drawSequence(SequenceDiagram diagram, SceneBuilder b) =>
    _SequencePainter(diagram, b).draw();

typedef _OpenFrame = ({
  FrameStart step,
  double top,
  Rect? tab,
  List<(double, TextPainter)> splits,
});

class _SequencePainter {
  _SequencePainter(this.diagram, this.b) {
    names = [
      for (final a in diagram.actors)
        b.text(a.label, bold: true, maxWidth: 160),
    ];
    texts = {
      for (final step in diagram.steps)
        step: switch (step) {
          SequenceMessage(:final text, :final number) => b.text(
            number == null ? text : '$number. $text',
            size: SceneBuilder.small,
            maxWidth: 240,
          ),
          SequenceNote(:final text) => b.text(text, size: SceneBuilder.small),
          FrameStart(:final text) || FrameSplit(:final text) => b.text(
            text.isEmpty ? '' : '[$text]',
            size: SceneBuilder.small,
            color: b.palette.fgSecondary,
            maxWidth: 320,
            align: TextAlign.left,
          ),
          FrameEnd() => b.text(''),
        },
    };
  }

  final SequenceDiagram diagram;
  final SceneBuilder b;
  late final List<TextPainter> names;
  late final Map<SequenceStep, TextPainter> texts;
  late final List<double> x = _columns();
  late final double headHeight =
      names.map((n) => n.height).reduce(math.max) + 20;

  /// Marks wait here, so the lifelines go down first.
  final _marks = <void Function()>[];
  final _frames = <_OpenFrame>[];
  var y = 0.0;

  double _headWidth(int i) =>
      math.max(names[i].width + 24 + (diagram.actors[i].person ? 18 : 0), 72);

  /// The middle of every lifeline, far enough apart for what is said between.
  List<double> _columns() {
    final gaps = [
      for (var i = 1; i < names.length; i++)
        (_headWidth(i - 1) + _headWidth(i)) / 2 + 28,
    ];
    void need(int from, int to, double width) {
      if (from < 0 || to > gaps.length || from >= to) return;
      final room = gaps.sublist(from, to).fold(0.0, (a, g) => a + g);
      for (var i = from; i < to && room < width; i++) {
        gaps[i] += (width - room) / (to - from);
      }
    }

    // Short spans first: they may already make the room a long one needs.
    final steps = [...diagram.steps]
      ..sort((p, q) => _span(p).compareTo(_span(q)));
    for (final step in steps) {
      final width = texts[step]!.width;
      switch (step) {
        case SequenceMessage(:final from, :final to) when from == to:
          need(from, from + 1, width + _loopWidth + 20);
        case SequenceMessage(:final from, :final to):
          need(math.min(from, to), math.max(from, to), width + 32);
        case SequenceNote(side: NoteSide.left, :final first):
          need(first - 1, first, width + 44);
        case SequenceNote(side: NoteSide.right, :final last):
          need(last, last + 1, width + 44);
        case SequenceNote(:final first, :final last) when first == last:
          need(first - 1, first, width / 2 + 24);
          need(first, first + 1, width / 2 + 24);
        case SequenceNote(:final first, :final last):
          need(first, last, width - 8);
        case FrameStart() || FrameSplit() || FrameEnd():
          break;
      }
    }
    var at = 0.0;
    return [0, for (final gap in gaps) at += gap];
  }

  int _span(SequenceStep step) => switch (step) {
    SequenceMessage(:final from, :final to) => (from - to).abs(),
    SequenceNote(:final first, :final last) => last - first,
    _ => 0,
  };

  void draw() {
    _heads(0);
    y = headHeight + _gap;
    diagram.steps.forEach(_step);
    y += 4;
    final bottom = y;
    for (final at in x) {
      b.line(
        Offset(at, headHeight),
        Offset(at, bottom),
        color: b.palette.strokeSubtle,
      );
    }
    for (final mark in _marks) {
      mark();
    }
    // A long one repeats its names where the reader ends up.
    if (bottom > 480) _heads(bottom);
    _describe();
  }

  void _heads(double top) {
    for (final (i, name) in names.indexed) {
      final box = Rect.fromCenter(
        center: Offset(x[i], top + headHeight / 2),
        width: _headWidth(i),
        height: headHeight,
      );
      b.nodes.add(box);
      b.rect(
        box,
        fill: b.palette.surfaceSunken,
        stroke: b.palette.strokeStrong,
        width: Cobalt.borderContainer,
      );
      final person = diagram.actors[i].person;
      if (person) _person(box.centerLeft + const Offset(18, 0));
      b.putCentred(name, box.center + Offset(person ? 9 : 0, 0));
    }
  }

  void _person(Offset at) {
    b.path(
      Path()
        ..addOval(Rect.fromCircle(center: at - const Offset(0, 5), radius: 4))
        ..addPolygon([
          at + const Offset(-6, 9),
          at + const Offset(-4, 1),
          at + const Offset(4, 1),
          at + const Offset(6, 9),
        ], true),
      fill: b.palette.fgSecondary,
    );
  }

  void _step(SequenceStep step) {
    final text = texts[step]!;
    switch (step) {
      case SequenceMessage(:final from, :final to) when from == to:
        _self(step, text);
      case SequenceMessage():
        _message(step, text);
      case SequenceNote():
        _note(step, text);
      case FrameStart():
        _open(step, text);
      case FrameSplit():
        if (_frames.last.step.kind == null) return;
        y += 2;
        _frames.last.splits.add((y, text));
        y += text.height + 10;
      case FrameEnd():
        _close(_frames.removeLast());
    }
  }

  void _message(SequenceMessage step, TextPainter text) {
    final (start, stop) = (x[step.from], x[step.to]);
    final way = Offset((stop - start).sign, 0);
    final top = y;
    final at = y + text.height + 5;
    _marks.add(() {
      b.put(text, Offset((start + stop - text.width) / 2, top), backed: true);
      _line(Offset(start, at), Offset(stop, at), step.dashed);
      drawHead(step.head, (at: Offset(stop, at), out: -way), b);
      if (step.both) {
        drawHead(EdgeHead.arrow, (at: Offset(start, at), out: way), b);
      }
    });
    y = at + _gap;
  }

  void _self(SequenceMessage step, TextPainter text) {
    final at = x[step.from];
    final top = y;
    final height = math.max(text.height, 18.0);
    _marks.add(() {
      _line(Offset(at, top), Offset(at + _loopWidth - 8, top), step.dashed);
      _line(
        Offset(at + _loopWidth - 8, top),
        Offset(at + _loopWidth - 8, top + height),
        step.dashed,
      );
      _line(
        Offset(at + _loopWidth - 8, top + height),
        Offset(at, top + height),
        step.dashed,
      );
      drawHead(step.head, (
        at: Offset(at, top + height),
        out: const Offset(1, 0),
      ), b);
      b.put(
        text,
        Offset(at + _loopWidth, top + (height - text.height) / 2),
        backed: true,
      );
    });
    y += height + _gap;
  }

  void _line(Offset from, Offset to, bool dashed) =>
      b.line(from, to, width: 1.5, dashed: dashed);

  void _note(SequenceNote step, TextPainter text) {
    final width = text.width + 20;
    final height = text.height + 12;
    final box = switch (step.side) {
      NoteSide.left => Rect.fromLTWH(
        x[step.first] - 12 - width,
        y,
        width,
        height,
      ),
      NoteSide.right => Rect.fromLTWH(x[step.last] + 12, y, width, height),
      NoteSide.over => Rect.fromCenter(
        center: Offset((x[step.first] + x[step.last]) / 2, y + height / 2),
        width: math.max(
          width,
          step.first == step.last ? 0 : x[step.last] - x[step.first] + 32,
        ),
        height: height,
      ),
    };
    _marks.add(() {
      b.rect(box, fill: b.palette.brandSubtle, stroke: b.palette.strokeSubtle);
      b.putCentred(text, box.center);
    });
    y += height + _gap - 2;
  }

  void _open(FrameStart step, TextPainter text) {
    final kind = step.kind;
    if (kind == null) {
      _frames.add((step: step, top: y, tab: null, splits: []));
      return;
    }
    final name = b.text(kind, size: SceneBuilder.small, bold: true);
    final left = _frameLeft;
    final tab = Rect.fromLTWH(left, y, name.width + 16, name.height + 6);
    _marks.add(() {
      b.rect(
        tab,
        fill: b.palette.surfaceSunken,
        stroke: b.palette.strokeSubtle,
      );
      b.putCentred(name, tab.center);
      b.put(text, tab.topRight + const Offset(8, 3), backed: true);
    });
    _frames.add((step: step, top: y, tab: tab, splits: []));
    y += math.max(tab.height, text.height) + 10;
  }

  int get _depth => _frames.where((f) => f.tab != null).length;
  double get _frameLeft => x.first - _headWidth(0) / 2 - 24 + _depth * 8;

  void _close(_OpenFrame frame) {
    final tab = frame.tab;
    if (tab == null) return;
    final last = x.length - 1;
    var right = x.last + _headWidth(last) / 2 + 24 - _depth * 8;
    // What is said to the right of the last lifeline stays inside.
    for (final MapEntry(key: step, value: text) in texts.entries) {
      final reach = switch (step) {
        SequenceMessage(:final from, :final to) when from == to && to == last =>
          x.last + _loopWidth + text.width + 12,
        SequenceNote(side: NoteSide.right, last: final to) when to == last =>
          x.last + text.width + 44,
        FrameStart() || FrameSplit() => tab.right + text.width + 12,
        _ => 0.0,
      };
      right = math.max(right, reach - _depth * 8);
    }
    final box = Rect.fromLTRB(tab.left, frame.top, right, y);
    _marks.add(() {
      b.rect(box, stroke: b.palette.strokeSubtle);
      for (final (at, text) in frame.splits) {
        b.line(
          Offset(box.left, at),
          Offset(box.right, at),
          color: b.palette.strokeSubtle,
          dashed: true,
        );
        b.put(text, Offset(box.left + 10, at + 4), backed: true);
      }
    });
    y += _gap - 4;
  }

  void _describe() {
    for (final actor in diagram.actors) {
      b.say(actor.label);
    }
    String name(int i) => diagram.actors[i].label;
    for (final step in diagram.steps) {
      switch (step) {
        case SequenceMessage(:final from, :final to, :final text):
          b.say('${name(from)} → ${name(to)}${text.isEmpty ? '' : ': $text'}');
        case SequenceNote(:final text):
          b.say(text);
        case FrameStart(:final kind?, :final text):
          b.say('$kind $text'.trim());
        case FrameSplit(:final text) when text.isNotEmpty:
          b.say(text);
        case FrameStart() || FrameSplit() || FrameEnd():
          break;
      }
    }
  }
}
