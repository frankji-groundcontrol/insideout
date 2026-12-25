import 'package:flutter/painting.dart';

import 'diagram_scene.dart';
import 'graph_model.dart';
import 'graph_routes.dart';

/// Draws the mark where a link meets a box, over the end of its line.
void drawHead(EdgeHead head, LinkEnd end, SceneBuilder b) {
  final out = end.out;
  final side = Offset(-out.dy, out.dx);

  /// [far] from the box, [wide] to the side of the line.
  Offset at(double far, [double wide = 0]) => end.at + out * far + side * wide;
  Path shape(List<Offset> points) => Path()..addPolygon(points, true);
  Path lines(List<(Offset, Offset)> all) {
    final path = Path();
    for (final (from, to) in all) {
      path
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
    }
    return path;
  }

  final ink = b.style.line;
  void draw(Path path, {Color? fill}) =>
      b.path(path, fill: fill, stroke: ink, width: 1.5);
  final bar = (at(6, -6), at(6, 6));
  final foot = [(at(12), at(0, -6)), (at(12), at(0, 6))];
  final ring = Path()..addOval(Rect.fromCircle(center: at(17), radius: 4));
  final kite = shape([at(0), at(8, -5), at(16), at(8, 5)]);
  switch (head) {
    case EdgeHead.none:
      break;
    case EdgeHead.arrow:
      b.path(shape([at(0), at(10, -5), at(10, 5)]), fill: ink);
    case EdgeHead.cross:
      draw(lines([(at(3, -5), at(13, 5)), (at(3, 5), at(13, -5))]));
    case EdgeHead.dot:
      draw(
        Path()..addOval(Rect.fromCircle(center: at(5), radius: 4)),
        fill: b.style.ground,
      );
    case EdgeHead.triangle:
      draw(shape([at(0), at(13, -7), at(13, 7)]), fill: b.style.ground);
    case EdgeHead.diamond:
      draw(kite, fill: ink);
    case EdgeHead.hollowDiamond:
      draw(kite, fill: b.style.ground);
    case EdgeHead.one:
      draw(lines([bar, (at(11, -6), at(11, 6))]));
    case EdgeHead.zeroOrOne:
      draw(lines([bar]));
      draw(ring, fill: b.style.ground);
    case EdgeHead.many:
      draw(lines([...foot, (at(16, -6), at(16, 6))]));
    case EdgeHead.zeroOrMany:
      draw(lines(foot));
      draw(ring, fill: b.style.ground);
  }
}
