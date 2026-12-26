import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/project/roadmap_tree.dart';

RoadmapNode _n(
  String id,
  int position, {
  String parent = 'r',
  String status = 'pending',
  String? deadline,
}) => RoadmapNode(
  id: id,
  projectId: 'p1',
  parentId: parent,
  title: id,
  description: '',
  status: status,
  position: position,
  deadline: deadline,
);

void main() {
  test('a move takes the place of the sibling it passes, across gaps', () {
    final all = [_n('a', 1), _n('b', 2), _n('c', 5), _n('x', 3, parent: 'a')];
    expect(roadmapMoves(all, all[0]), (up: null, down: 2));
    expect(roadmapMoves(all, all[1]), (up: 1, down: 5));
    expect(roadmapMoves(all, all[2]), (up: 2, down: null));
    expect(roadmapMoves(all, all[3]), (up: null, down: null));
  });

  test('Mine starts with open work, the nearest date first', () {
    final sorted = roadmapOpenFirst([
      _n('done', 0, status: 'done', deadline: '2026-01-01T12:00:00Z'),
      _n('undated', 1),
      _n('later', 2, deadline: '2027-02-01T12:00:00Z'),
      _n('soon', 3, deadline: '2026-12-27T12:00:00Z'),
    ]);
    expect(sorted.map((n) => n.id), ['soon', 'later', 'undated', 'done']);
  });
}
