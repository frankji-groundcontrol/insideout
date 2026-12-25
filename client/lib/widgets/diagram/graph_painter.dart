import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../theme/cobalt.dart';
import 'diagram_scene.dart';
import 'graph_heads.dart';
import 'graph_layout.dart';
import 'graph_model.dart';
import 'graph_node_table.dart';
import 'graph_placer.dart';
import 'graph_routes.dart';
import 'graph_shapes.dart';

/// Draws a flowchart, state, class or entity diagram.
void drawGraph(DiagramGraph graph, SceneBuilder b) {
  final plain = {
    for (final n in graph.nodes.values)
      if (n.sections == null) n.id: b.text(n.label),
  };
  final tables = {
    for (final n in graph.nodes.values)
      if (n.sections != null) n.id: NodeTable(n, b),
  };
  final labels = {
    for (final e in graph.edges)
      if (e.label.isNotEmpty)
        e: b.text(
          e.label,
          size: SceneBuilder.small,
          color: b.palette.fgSecondary,
        ),
  };
  final titles = {
    for (final g in graph.groups.values)
      g.id: b.text(
        g.title,
        size: SceneBuilder.small,
        bold: true,
        color: b.palette.fgSecondary,
      ),
  };
  final layout = graphLayout(
    graph,
    nodeSizes: {
      for (final MapEntry(key: id, value: text) in plain.entries)
        id: _nodeSize(graph, id, text),
      for (final MapEntry(key: id, value: table) in tables.entries)
        id: table.size,
    },
    titleSizes: titles.map((id, t) => MapEntry(id, t.size)),
    labelSizes: labels.map(
      (e, t) => MapEntry(e, Size(t.width + 8, t.height + 4)),
    ),
  );
  for (final id in graph.groups.keys) {
    b.rect(layout.groups[id]!, stroke: b.palette.strokeSubtle);
  }
  _drawLinks(graph, layout, labels, b);
  titles.forEach((id, title) {
    final box = layout.groups[id]!;
    b.put(title, box.topLeft + const Offset(14, 10), backed: true);
  });
  plain.forEach(
    (id, text) => _drawNode(graph.nodes[id]!, layout.nodes[id]!, text, b),
  );
  tables.forEach((id, table) => table.draw(layout.nodes[id]!.topLeft));
  b.nodes.addAll(layout.nodes.values);
  labels.forEach((edge, text) {
    if (layout.labels[edge] case final at?) {
      b.putCentred(text, at, backed: true);
    }
  });
  _describe(graph, b);
}

Size _nodeSize(DiagramGraph graph, String id, TextPainter text) {
  final shape = graph.nodes[id]!.shape;
  final size = shapeSize(shape, text.size);
  return shape == NodeShape.bar &&
          (graph.direction == GraphDirection.right ||
              graph.direction == GraphDirection.left)
      ? size.flipped
      : size;
}

void _drawNode(GraphNode node, Rect box, TextPainter text, SceneBuilder b) {
  final palette = b.palette;
  final (outline, detail) = shapePath(node.shape, box);
  final mark = switch (node.shape) {
    NodeShape.start || NodeShape.end || NodeShape.bar => true,
    _ => false,
  };
  final hollow = node.shape == NodeShape.end;
  b.path(
    outline,
    fill: hollow
        ? b.style.ground
        : mark
        ? palette.fgPrimary
        : palette.surfaceSunken,
    stroke: mark ? palette.fgPrimary : palette.strokeStrong,
    width: hollow ? Cobalt.borderContainer : 1.5,
  );
  if (detail != null) {
    b.path(
      detail,
      fill: hollow ? palette.fgPrimary : null,
      stroke: hollow ? null : palette.strokeStrong,
      width: 1.5,
    );
  }
  if (mark || node.label.isEmpty) return;
  final shift = switch (node.shape) {
    NodeShape.flag => const Offset(7, 0),
    NodeShape.cylinder => const Offset(0, 6),
    _ => Offset.zero,
  };
  b.putCentred(text, box.center + shift);
}

void _drawLinks(
  DiagramGraph graph,
  GraphLayout layout,
  Map<GraphEdge, TextPainter> labels,
  SceneBuilder b,
) {
  final links = linkPaths(graph, layout);
  links.forEach((edge, link) {
    if (edge.line == EdgeLine.hidden) return;
    _stroke(edge, link.path, b);
    drawHead(edge.tail, link.from, b);
    drawHead(edge.head, link.to, b);
  });
  links.forEach((edge, link) {
    for (final (label, id, end) in [
      (edge.fromLabel, edge.from, link.from),
      (edge.toLabel, edge.to, link.to),
    ]) {
      if (label.isEmpty) continue;
      _count(label, end, [
        for (final MapEntry(key: e, value: l) in links.entries)
          if (e.from == id || e.to == id) l.path,
      ], b);
    }
  });
  for (final edge in graph.edges) {
    if (edge.from != edge.to) continue;
    final box = layout.nodes[edge.from];
    if (box == null) continue;
    final at = box.centerRight;
    final reach = math.min(box.height / 4, 12.0);
    final inset = shapeInset(
      graph.nodes[edge.from]!.shape,
      box.size,
      const Offset(1, 0),
      reach / (box.height / 2),
    );
    final (start, stop) = (
      at + Offset(-inset, -reach),
      at + Offset(-inset, reach),
    );
    _stroke(
      edge,
      Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(
          at.dx + 32,
          start.dy - 8,
          at.dx + 32,
          stop.dy + 8,
          stop.dx,
          stop.dy,
        ),
      b,
    );
    drawHead(edge.head, (at: stop, out: const Offset(1, 0)), b);
    final label = labels[edge];
    if (label != null) b.put(label, at + Offset(30, -label.height / 2));
  }
}

void _stroke(GraphEdge edge, Path path, SceneBuilder b) => b.path(
  path,
  stroke: b.style.line,
  width: edge.line == EdgeLine.thick ? 3 : 1.5,
  dash: edge.line == EdgeLine.dotted ? const [4, 4] : null,
);

/// How many, beside the end of a link, where the [paths] near it leave the
/// most room.
void _count(String label, LinkEnd end, List<Path> paths, SceneBuilder b) {
  final text = b.text(
    label,
    size: SceneBuilder.small,
    color: b.palette.fgSecondary,
  );
  final (w, h) = (text.width, text.height);
  final places = [
    for (final away in const [8.0, 18.0])
      if (end.out.dx == 0) ...[
        Offset(away, end.out.dy > 0 ? 6 : -6 - h),
        Offset(-away - w, end.out.dy > 0 ? 6 : -6 - h),
      ] else ...[
        Offset(end.out.dx > 0 ? 6 : -6 - w, -away - h),
        Offset(end.out.dx > 0 ? 6 : -6 - w, away),
      ],
  ].map((at) => (end.at + at) & text.size).toList();
  final covered = List.filled(places.length, 0);
  for (final metric in paths.expand((p) => p.computeMetrics())) {
    for (var at = 0.0; at < metric.length; at += 3) {
      final point = metric.getTangentForOffset(at)!.position;
      for (final (i, place) in places.indexed) {
        if (place.inflate(2).contains(point)) covered[i]++;
      }
    }
  }
  b.put(text, places[covered.indexOf(covered.reduce(math.min))].topLeft);
}

void _describe(DiagramGraph graph, SceneBuilder b) {
  for (final node in graph.nodes.values) {
    if (node.label.isEmpty) continue;
    final rows = [
      for (final section in node.sections ?? const <List<List<String>>>[])
        for (final row in section) row.join(' ').trim(),
    ];
    b.say(rows.isEmpty ? node.label : '${node.label}: ${rows.join(', ')}');
  }
  String name(String id) =>
      graph.groups[id]?.title ??
      switch (graph.nodes[id]!) {
        GraphNode(shape: NodeShape.start) => '●',
        GraphNode(shape: NodeShape.end) => '◎',
        GraphNode(label: '', :final id) => id,
        GraphNode(:final label) => label,
      };
  for (final e in graph.edges) {
    final ends = [
      name(e.from),
      if (e.fromLabel.isNotEmpty) e.fromLabel,
      '→',
      if (e.toLabel.isNotEmpty) e.toLabel,
      name(e.to),
    ].join(' ');
    b.say(e.label.isEmpty ? ends : '$ends: ${e.label}');
  }
}
