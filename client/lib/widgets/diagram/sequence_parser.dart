import 'diagram_source.dart';
import 'graph_model.dart' show EdgeHead;

class SequenceActor {
  SequenceActor(this.id, {required this.person});

  final String id;
  late String label = id;
  bool person;
}

sealed class SequenceStep {}

class SequenceMessage extends SequenceStep {
  SequenceMessage(
    this.from,
    this.to,
    this.text,
    this.head, {
    required this.dashed,
    required this.both,
    this.number,
  });

  final int from;
  final int to;
  final String text;
  final EdgeHead head;
  final bool dashed;

  /// An arrow at each end.
  final bool both;
  final int? number;
}

enum NoteSide { left, right, over }

class SequenceNote extends SequenceStep {
  SequenceNote(this.side, this.first, this.last, this.text);

  final NoteSide side;
  final int first;
  final int last;
  final String text;
}

/// `loop`, `alt`, `opt`, `par` and their like; null [kind] for one that is
/// only a coloured ground, which is not drawn.
class FrameStart extends SequenceStep {
  FrameStart(this.kind, this.text);

  final String? kind;
  final String text;
}

/// `else`, `and`, `option`.
class FrameSplit extends SequenceStep {
  FrameSplit(this.text);

  final String text;
}

class FrameEnd extends SequenceStep {}

class SequenceDiagram {
  final actors = <SequenceActor>[];
  final steps = <SequenceStep>[];
}

final _actor = RegExp(
  r'^(?:create\s+)?(participant|actor)\s+(.+?)(?:\s+as\s+(.+))?$',
);
final _message = RegExp(
  r'^(.+?)\s*(<<-->>|<<->>|-->>|->>|--\)|-\)|--x|-x|-->|->)\s*[+-]?\s*([^:]+?)\s*(?::\s*(.*))?$',
);
final _note = RegExp(
  r'^note\s+(left of|right of|over)\s+([^:]+):\s*(.*)$',
  caseSensitive: false,
);
final _frame = RegExp(r'^(loop|alt|opt|par|critical|break|rect)\b\s*(.*)$');
final _split = RegExp(r'^(?:else|and|option)\b\s*(.*)$');
final _ignored = RegExp(
  r'^(?:activate|deactivate|destroy|links?|properties|title)\b',
);

/// Reads a `sequenceDiagram`.
SequenceDiagram parseSequence(DiagramSource source) {
  final parser = _SequenceParser();
  source.lines
      .expand((line) => line.split(RegExp(r'(?<![#&]\w{1,8});')))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .forEach(parser.read);
  if (parser.open.isNotEmpty) broken('block without end');
  if (parser.out.actors.isEmpty) broken('no participants');
  return parser.out;
}

class _SequenceParser {
  final out = SequenceDiagram();

  /// Open blocks; false for a `box`, which holds only participants.
  final open = <bool>[];
  final _index = <String, int>{};
  int? _number;

  void read(String line) {
    if (_ignored.hasMatch(line)) return;
    if (line.startsWith('autonumber')) {
      _number = line.endsWith('off')
          ? null
          : int.tryParse(line.split(' ').elementAtOrNull(1) ?? '') ?? 1;
    } else if (_actor.firstMatch(line) case final m?) {
      final id = m[2]!.replaceAll(RegExp(r'@\{.*\}$'), '').trim();
      final actor = out.actors[_find(id)]..person = m[1] == 'actor';
      if (m[3] != null) actor.label = cleanLabel(m[3]!);
    } else if (_note.firstMatch(line) case final m?) {
      _addNote(m);
    } else if (_message.firstMatch(line) case final m?) {
      _addMessage(m);
    } else if (RegExp(r'^box\b').hasMatch(line)) {
      open.add(false);
    } else if (_frame.firstMatch(line) case final m?) {
      open.add(true);
      _add(
        m[1] == 'rect'
            ? FrameStart(null, '')
            : FrameStart(m[1]!, cleanLabel(m[2]!)),
      );
    } else if (_split.firstMatch(line) case final m?
        when open.lastOrNull ?? false) {
      _add(FrameSplit(cleanLabel(m[1]!)));
    } else if (line == 'end' && open.isNotEmpty) {
      if (open.removeLast()) _add(FrameEnd());
    } else {
      broken(line);
    }
  }

  void _add(SequenceStep step) {
    out.steps.add(step);
    checkSize(out.actors.length, out.steps.length);
  }

  int _find(String raw) {
    final id = cleanLabel(raw);
    return _index.putIfAbsent(id, () {
      out.actors.add(SequenceActor(id, person: false));
      checkSize(out.actors.length);
      return out.actors.length - 1;
    });
  }

  void _addNote(RegExpMatch m) {
    final about = m[2]!.split(',').map(_find).toList()..sort();
    final side = switch (m[1]!.toLowerCase()) {
      'left of' => NoteSide.left,
      'right of' => NoteSide.right,
      _ => NoteSide.over,
    };
    _add(SequenceNote(side, about.first, about.last, cleanLabel(m[3]!)));
  }

  void _addMessage(RegExpMatch m) {
    final arrow = m[2]!;
    _add(
      SequenceMessage(
        _find(m[1]!),
        _find(m[3]!),
        cleanLabel(m[4] ?? ''),
        arrow.endsWith('x')
            ? EdgeHead.cross
            : arrow.endsWith('>>') || arrow.endsWith(')')
            ? EdgeHead.arrow
            : EdgeHead.none,
        dashed: arrow.contains('--'),
        both: arrow.startsWith('<<'),
        number: _number,
      ),
    );
    if (_number case final n?) _number = n + 1;
  }
}
