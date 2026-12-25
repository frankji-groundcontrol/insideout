import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/deadlines/due.dart';
import 'package:insideout/features/my_work/my_work_data.dart';

RoadmapNode _node(
  String id, {
  String? parent,
  String? owner,
  String? due,
  String status = 'pending',
  List<String> on = const [],
}) => RoadmapNode(
  id: id,
  projectId: 'p',
  parentId: parent,
  title: id,
  description: '',
  status: status,
  position: 0,
  deadline: due == null ? null : '${due}T12:00:00Z',
  // As the server counts them on 2026-12-26.
  daysLeft: due == null
      ? null
      : DateTime.parse(
          '${due}T00:00:00Z',
        ).difference(DateTime.utc(2026, 12, 26)).inDays,
  ownerId: owner,
  ownerName: owner ?? '',
  dependsOn: on,
);

MyRoadmapRoot _root(RoadmapNode n) => MyRoadmapRoot(
  read: RoadmapNodeRead(
    node: n,
    ancestors: const [],
    projectId: 'p',
    projectName: 'P',
  ),
);

void main() {
  // plan > {mine > {a, b > b1, given(leo) > g1}, theirs(leo)}, calm(me)
  final nodes = [
    _node('plan'),
    _node('calm', parent: 'plan', owner: 'me', due: '2027-01-30'),
    _node('mine', parent: 'plan', owner: 'me'),
    _node('a', parent: 'mine', due: '2026-12-26', on: ['theirs', 'b1']),
    _node('b', parent: 'mine', due: '2026-12-25'),
    _node('b1', parent: 'b', due: '2026-12-20', status: 'done'),
    _node('given', parent: 'mine', owner: 'leo'),
    _node('g1', parent: 'given', due: '2026-12-01'),
    _node('theirs', parent: 'plan', owner: 'leo'),
  ];
  RoadmapNode at(String id) => nodes.firstWhere((n) => n.id == id);
  final work = MyWork(
    userId: 'me',
    roots: [_root(at('calm')), _root(at('mine')), _root(_node('deleted'))],
    all: nodes,
  );
  List<String> ids(Iterable<RoadmapNode> n) => [for (final x in n) x.id];

  test('the tree unfolds level by level, the root with late work first', () {
    expect(ids(work.lines({}).map((l) => l.node)), ['mine', 'calm']);
    final open = work.lines({'mine', 'given'});
    expect(ids(open.map((l) => l.node)), [
      'mine',
      'a',
      'b',
      'given',
      'g1',
      'calm',
    ]);
    expect(open.map((l) => l.depth), [0, 1, 1, 1, 2, 0]);
    expect(work.pathOf(at('b1')), ['P', 'plan', 'mine', 'b']);
  });

  test('a task is late only once its due day has ended', () {
    expect(work.daysLeft(at('a')), 0);
    expect(work.dueGroup(at('a')), DueGroup.soon);
    expect(work.daysLeft(at('b')), -1);
    expect(work.daysLeft(at('b1')), isNull, reason: 'finished');
    expect(work.lateWithin(at('mine')), 2, reason: 'b, and g1 handed to leo');
  });

  test('by date leaves out finished work and what someone else holds', () {
    final groups = work.byDate();
    expect(ids(groups[DueGroup.late]!), ['b']);
    expect(ids(groups[DueGroup.soon]!), ['a']);
    expect(ids(groups[DueGroup.later]!), ['calm']);
    expect(groups[DueGroup.none], isEmpty);
  });

  test('waiting names only unfinished work of others', () {
    final [(:node, :on)] = work.waiting();
    expect(node.id, 'a');
    expect([for (final d in on) d.id], ['theirs']);
  });

  test('only tasks in the person’s trees open', () {
    expect(work.task('g1')?.id, 'g1');
    expect(work.task('theirs'), isNull);
    expect(work.task(null), isNull);
  });
}
