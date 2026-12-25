import 'dart:math' as math;
import 'dart:ui';

import '../../features/project/roadmap_flow_layout.dart' show FlowLink;
import 'graph_model.dart';

/// A link between two items of one group.
typedef RankLink = ({GraphEdge edge, String from, String to, Size label});

/// How a link crosses a group's border: [out] when it leaves in the direction
/// of the ranks, [flipped] when the link itself points against them.
typedef RankPort = ({bool out, bool flipped});

/// The way of one link through the ranks: from an item (null for the group's
/// border) over its lanes to an item or the border.
typedef RankRun = ({
  String? from,
  List<String> lanes,
  String? to,
  String? label,
  bool flipped,
});

/// The items of one group sorted into ranks so that links run forward, with a
/// lane in every rank a link passes and room in it for the link's label.
class GraphRanks {
  GraphRanks({
    required this.items,
    required List<RankLink> links,
    required Map<GraphEdge, (String, RankPort)> ports,
  }) {
    final pairs = {
      for (final l in links)
        l.from.compareTo(l.to) < 0 ? (l.from, l.to) : (l.to, l.from),
    };
    doubled =
        links.any((l) => l.label != Size.zero) || pairs.length < links.length;
    _turn(links);
    _rank(links);
    _wrapLoose(links);
    _addLanes(links, ports);
    _addColumns();
  }

  /// Lanes cost as much as items.
  static const _maxLanes = 4000;

  final List<String> items;

  /// Every second rank holds only lanes, so labels sit between the items.
  late final bool doubled;
  final columns = <List<String>>[];
  final legs = <FlowLink>[];
  final lanes = <String, Size>{};
  final rankOf = <String, int>{};
  final runs = <GraphEdge, RankRun>{};

  /// Links that point backward, so the rest has no cycle.
  final _back = <GraphEdge>{};

  /// Items, each before everything it links to.
  final _order = <String>[];

  int get _unit => doubled ? 2 : 1;

  /// The links that reach into item [id] from outside it.
  Map<GraphEdge, RankPort> portsOf(String id) => {
    for (final MapEntry(key: edge, value: run) in runs.entries)
      if (run.from == id && !_endsAt(edge, id))
        edge: (out: true, flipped: run.flipped)
      else if (run.to == id && !_endsAt(edge, id))
        edge: (out: false, flipped: run.flipped),
  };

  bool _endsAt(GraphEdge edge, String id) => edge.from == id || edge.to == id;

  void _turn(List<RankLink> links) {
    final outs = <String, List<RankLink>>{};
    for (final l in links) {
      outs.putIfAbsent(l.from, () => []).add(l);
    }
    final state = <String, bool>{};
    void visit(String id) {
      state[id] = true;
      for (final l in outs[id] ?? const <RankLink>[]) {
        final open = state[l.to];
        if (open == null) visit(l.to);
        if (open == true) _back.add(l.edge);
      }
      state[id] = false;
      _order.add(id);
    }

    final reached = {for (final l in links) l.to};
    for (final id in [...items.where((i) => !reached.contains(i)), ...items]) {
      if (!state.containsKey(id)) visit(id);
    }
    final forward = _order.reversed.toList();
    _order
      ..clear()
      ..addAll(forward);
  }

  (String, String) _ends(RankLink l) =>
      _back.contains(l.edge) ? (l.to, l.from) : (l.from, l.to);

  void _rank(List<RankLink> links) {
    final ins = <String, List<(String, int)>>{};
    final outs = <String, List<(String, int)>>{};
    for (final l in links) {
      final (a, b) = _ends(l);
      ins.putIfAbsent(b, () => []).add((a, l.edge.length * _unit));
      outs.putIfAbsent(a, () => []).add((b, l.edge.length * _unit));
    }
    for (final id in _order) {
      rankOf[id] = (ins[id] ?? const []).fold(
        0,
        (rank, link) => math.max(rank, rankOf[link.$1]! + link.$2),
      );
    }
    // An item nothing leads to moves up to what it leads to.
    for (final id in _order.reversed) {
      final next = outs[id];
      if (ins[id] != null || next == null) continue;
      rankOf[id] = next
          .map((link) => rankOf[link.$1]! - link.$2)
          .reduce(math.min);
    }
  }

  /// Many items without links stand in several ranks, not one long row.
  void _wrapLoose(List<RankLink> links) {
    final linked = {
      for (final l in links) ...[l.from, l.to],
    };
    final loose = [
      for (final id in items)
        if (!linked.contains(id)) id,
    ];
    final perRank = math.max(4, math.sqrt(loose.length).ceil());
    for (final (i, id) in loose.indexed) {
      rankOf[id] = i ~/ perRank * _unit;
    }
  }

  void _addLanes(
    List<RankLink> links,
    Map<GraphEdge, (String, RankPort)> ports,
  ) {
    final last = rankOf.values.fold(0, math.max);
    for (final l in links) {
      final (from, to) = _ends(l);
      final passed = _lanes(rankOf[from]! + 1, rankOf[to]!);
      String? label;
      if (l.label != Size.zero) {
        // Even places are the ranks that hold only lanes.
        label = passed[passed.length ~/ 2 ~/ 2 * 2];
        lanes[label] = l.label;
      }
      _run(l.edge, from, passed, to, label, _back.contains(l.edge));
    }
    ports.forEach((edge, port) {
      final (id, (:out, :flipped)) = port;
      final rank = rankOf[id]!;
      final passed = out ? _lanes(rank + 1, last + 1) : _lanes(0, rank);
      _run(edge, out ? id : null, passed, out ? null : id, null, flipped);
    });
  }

  List<String> _lanes(int start, int end) {
    if (lanes.length + end - start > _maxLanes) {
      throw const FormatException('Too large');
    }
    final out = <String>[];
    for (var rank = start; rank < end; rank++) {
      // A space first: no item can be called that.
      final id = ' lane ${lanes.length}';
      lanes[id] = Size.zero;
      rankOf[id] = rank;
      out.add(id);
    }
    return out;
  }

  void _run(
    GraphEdge edge,
    String? from,
    List<String> passed,
    String? to,
    String? label,
    bool flipped,
  ) {
    runs[edge] = (
      from: from,
      lanes: passed,
      to: to,
      label: label,
      flipped: flipped,
    );
    final chain = [?from, ...passed, ?to];
    for (var i = 1; i < chain.length; i++) {
      legs.add((chain[i - 1], chain[i], 1));
    }
  }

  /// Closes up ranks nothing stands in.
  void _addColumns() {
    final used = rankOf.values.toSet().toList()..sort();
    final place = {for (final (i, rank) in used.indexed) rank: i};
    columns.addAll([for (final _ in used) []]);
    rankOf.updateAll((id, rank) => place[rank]!);
    for (final id in [...items, ...lanes.keys]) {
      columns[rankOf[id]!].add(id);
    }
  }
}
