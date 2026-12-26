import 'dart:math';
import 'dart:typed_data';

enum DiffKind { same, removed, added }

/// Whole lines of one kind. A part is marked where the words themselves
/// changed.
class DiffBlock {
  DiffBlock(this.kind, this.parts);

  final DiffKind kind;
  final List<({String text, bool marked})> parts;

  String get text => parts.map((p) => p.text).join();

  bool get whole => parts.every((p) => p.marked);

  String get changedWords =>
      parts.where((p) => p.marked).map((p) => p.text.trim()).join(' ');
}

/// [rough]: too long to compare word by word everywhere.
typedef TextDiff = ({List<DiffBlock> blocks, bool rough});

/// Comparing is lines times lines, then words times words: past this many
/// steps for one text, whole lines are marked, or the whole text.
const _maxSteps = 1500000;

/// More blocks than this are slow to draw, and to read.
const _maxBlocks = 100;

/// A CJK character is a word; every other one runs to the next space or sign.
final _word = RegExp(
  r'[\p{sc=Han}\p{sc=Hiragana}\p{sc=Katakana}]'
  r'|(?:(?![\p{sc=Han}\p{sc=Hiragana}\p{sc=Katakana}])[\p{L}\p{M}\p{N}_])+'
  r'|\s+|.',
  unicode: true,
);

/// What was removed from [before] and added in [after]: the lines that differ,
/// and inside each group of them the words.
TextDiff diffText(String before, String after) {
  final old = before.isEmpty ? const <String>[] : before.split('\n');
  final now = after.isEmpty ? const <String>[] : after.split('\n');
  final blocks = <DiffBlock>[];
  var steps = _maxSteps;
  var rough = false;

  ({List<bool> a, List<bool> b})? common(List<String> a, List<String> b) {
    final found = _common(a, b, steps);
    steps -= found?.steps ?? 0;
    rough |= found == null;
    return found == null ? null : (a: found.a, b: found.b);
  }

  void changed(List<String> removed, List<String> added) {
    final a = removed.join('\n'), b = added.join('\n');
    List<bool>? keptA, keptB;
    final wordsA = _words(a), wordsB = _words(b);
    if (removed.isNotEmpty && added.isNotEmpty) {
      final kept = common(wordsA, wordsB);
      // Text with little in common is easier to read whole.
      if (kept != null &&
          _length(wordsA, kept.a) * 2 >= min(a.length, b.length)) {
        (keptA, keptB) = (kept.a, kept.b);
      }
    }
    if (removed.isNotEmpty) {
      blocks.add(DiffBlock(DiffKind.removed, _parts(a, wordsA, keptA)));
    }
    if (added.isNotEmpty) {
      blocks.add(DiffBlock(DiffKind.added, _parts(b, wordsB, keptB)));
    }
  }

  final kept = common(old, now);
  if (kept == null) {
    changed(old, now);
    return (blocks: blocks, rough: true);
  }
  var i = 0, j = 0;
  while (i < old.length || j < now.length) {
    final fromI = i, fromJ = j;
    while (i < old.length && !kept.a[i]) {
      i++;
    }
    while (j < now.length && !kept.b[j]) {
      j++;
    }
    if (i > fromI || j > fromJ) {
      changed(old.sublist(fromI, i), now.sublist(fromJ, j));
    }
    final same = i;
    while (i < old.length && kept.a[i] && j < now.length && kept.b[j]) {
      i++;
      j++;
    }
    if (i > same) {
      blocks.add(
        DiffBlock(DiffKind.same, [
          (text: old.sublist(same, i).join('\n'), marked: false),
        ]),
      );
    }
  }
  if (blocks.length <= _maxBlocks) return (blocks: blocks, rough: rough);
  return (
    blocks: [
      DiffBlock(DiffKind.removed, [(text: before, marked: true)]),
      DiffBlock(DiffKind.added, [(text: after, marked: true)]),
    ],
    rough: true,
  );
}

List<String> _words(String text) => [
  for (final m in _word.allMatches(text)) m[0]!,
];

/// The letters of [words] that are [kept], without the spaces.
int _length(List<String> words, List<bool> kept) {
  var n = 0;
  for (var i = 0; i < words.length; i++) {
    if (kept[i]) n += words[i].trim().length;
  }
  return n;
}

List<({String text, bool marked})> _parts(
  String text,
  List<String> words,
  List<bool>? kept,
) {
  if (kept == null) return [(text: text, marked: true)];
  final parts = <({String text, bool marked})>[];
  var from = 0;
  for (var i = 1; i <= words.length; i++) {
    if (i < words.length && kept[i] == kept[from]) continue;
    parts.add((text: words.sublist(from, i).join(), marked: !kept[from]));
    from = i;
  }
  return parts;
}

/// Which entries of [a] and [b] belong to their longest common subsequence;
/// null when that takes more than [maxSteps].
({List<bool> a, List<bool> b, int steps})? _common(
  List<String> a,
  List<String> b,
  int maxSteps,
) {
  final keptA = List.filled(a.length, false);
  final keptB = List.filled(b.length, false);
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    keptA[start] = keptB[start] = true;
    start++;
  }
  var endA = a.length, endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    keptA[--endA] = keptB[--endB] = true;
  }
  final n = endA - start, m = endB - start, width = m + 1;
  final steps = n * m;
  if (steps > maxSteps) return null;
  // best[i * width + j]: the longest for what is left from i and from j.
  final best = Int32List((n + 1) * width);
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      best[i * width + j] = a[start + i] == b[start + j]
          ? best[(i + 1) * width + j + 1] + 1
          : max(best[(i + 1) * width + j], best[i * width + j + 1]);
    }
  }
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (a[start + i] == b[start + j]) {
      keptA[start + i++] = keptB[start + j++] = true;
    } else if (best[(i + 1) * width + j] >= best[i * width + j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return (a: keptA, b: keptB, steps: steps);
}
