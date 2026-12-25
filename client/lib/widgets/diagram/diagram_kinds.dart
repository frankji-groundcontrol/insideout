import 'class_parser.dart';
import 'diagram_scene.dart';
import 'diagram_source.dart';
import 'er_parser.dart';
import 'flow_parser.dart';
import 'gantt_painter.dart';
import 'gantt_parser.dart';
import 'graph_painter.dart';
import 'mindmap_diagram.dart';
import 'pie_diagram.dart';
import 'quadrant_diagram.dart';
import 'sequence_painter.dart';
import 'sequence_parser.dart';
import 'state_parser.dart';
import 'timeline_diagram.dart';
import 'xychart_painter.dart';
import 'xychart_parser.dart';

/// [source] read and laid out, or null when it is of a kind that is not
/// supported, broken, or too large to lay out.
DiagramScene? buildDiagram(String source, DiagramStyle style) {
  final b = SceneBuilder(style);
  try {
    _draw(DiagramSource.read(source), b);
    final scene = b.finish();
    if (scene.size.isFinite) return scene;
    scene.dispose();
    return null;
  } catch (_) {
    // The text comes from a model or another member: whatever is wrong with
    // it, the reader gets the text.
    b.discard();
    return null;
  }
}

void _draw(DiagramSource source, SceneBuilder b) {
  switch (source.kind) {
    case 'graph' || 'flowchart' || 'flowchart-elk':
      drawGraph(parseFlow(source), b);
    case 'stateDiagram' || 'stateDiagram-v2':
      drawGraph(parseState(source), b);
    case 'classDiagram' || 'classDiagram-v2':
      drawGraph(parseClasses(source), b);
    case 'erDiagram':
      drawGraph(parseEntities(source), b);
    case 'sequenceDiagram':
      drawSequence(parseSequence(source), b);
    case 'pie':
      drawPie(parsePie(source), b);
    case 'xychart-beta' || 'xychart':
      drawXyChart(parseXyChart(source), b);
    case 'gantt':
      drawGantt(parseGantt(source), b);
    case 'timeline':
      drawTimeline(parseTimeline(source), b);
    case 'mindmap':
      drawMindmap(parseMindmap(source), b);
    case 'quadrantChart':
      drawQuadrant(parseQuadrant(source), b);
    default:
      broken(source.header);
  }
}
