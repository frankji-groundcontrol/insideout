import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/widgets/diagram/class_parser.dart';
import 'package:insideout/widgets/diagram/diagram_source.dart';
import 'package:insideout/widgets/diagram/er_parser.dart';
import 'package:insideout/widgets/diagram/flow_parser.dart';
import 'package:insideout/widgets/diagram/graph_model.dart';
import 'package:insideout/widgets/diagram/state_parser.dart';

DiagramGraph _flow(String body, [String head = 'graph TD']) =>
    parseFlow(DiagramSource.read('$head\n$body'));

List<String> _links(DiagramGraph graph) => [
  for (final e in graph.edges)
    '${e.from}>${e.to}${e.label.isEmpty ? '' : ':${e.label}'}',
];

void main() {
  test('every flowchart shape is read with its label', () {
    const shapes = {
      'A[x]': NodeShape.box,
      'A(x)': NodeShape.box,
      'A([x])': NodeShape.stadium,
      'A[[x]]': NodeShape.subroutine,
      'A[(x)]': NodeShape.cylinder,
      'A((x))': NodeShape.circle,
      'A(((x)))': NodeShape.doubleCircle,
      'A{x}': NodeShape.diamond,
      'A{{x}}': NodeShape.hexagon,
      'A>x]': NodeShape.flag,
      'A[/x/]': NodeShape.slantRight,
      r'A[\x\]': NodeShape.slantLeft,
      r'A[/x\]': NodeShape.trapezoid,
      r'A[\x/]': NodeShape.trapezoidDown,
      'A@{ shape: cyl, label: "x" }': NodeShape.cylinder,
    };
    shapes.forEach((source, shape) {
      final node = _flow(source).nodes['A']!;
      expect((node.shape, node.label), (shape, 'x'), reason: source);
    });
  });

  test('labels lose their quotes and markup', () {
    String label(String text) => _flow('A[$text]').nodes['A']!.label;
    expect(label('"a (b) [c]; d"'), 'a (b) [c]; d');
    expect(label('a<br/>b<br>c'), 'a\nb\nc');
    expect(label('"`**bold** #quot;x#quot;`"'), 'bold "x"');
    expect(label('读（写）'), '读（写）');
    expect(_flow('A(f(x))').nodes['A']!.label, 'f(x)');
  });

  test('every link is read with its line, ends and label', () {
    const none = EdgeHead.none, arrow = EdgeHead.arrow;
    const links = {
      'A-->B': (EdgeLine.solid, none, arrow, ''),
      'A --- B': (EdgeLine.solid, none, none, ''),
      'A -.-> B': (EdgeLine.dotted, none, arrow, ''),
      'A -.- B': (EdgeLine.dotted, none, none, ''),
      'A ==> B': (EdgeLine.thick, none, arrow, ''),
      'A <--> B': (EdgeLine.solid, arrow, arrow, ''),
      'A --x B': (EdgeLine.solid, none, EdgeHead.cross, ''),
      'A o--o B': (EdgeLine.solid, EdgeHead.dot, EdgeHead.dot, ''),
      'A ~~~ B': (EdgeLine.hidden, none, none, ''),
      'A--yes-->B': (EdgeLine.solid, none, arrow, 'yes'),
      'A -- two words --> B': (EdgeLine.solid, none, arrow, 'two words'),
      'A -->|"a | b"| B': (EdgeLine.solid, none, arrow, 'a | b'),
      'A -. maybe .-> B': (EdgeLine.dotted, none, arrow, 'maybe'),
      'A == must ==> B': (EdgeLine.thick, none, arrow, 'must'),
      'A e1@--> B': (EdgeLine.solid, none, arrow, ''),
    };
    links.forEach((source, expected) {
      final e = _flow(source).edges.single;
      expect((e.from, e.to), ('A', 'B'), reason: source);
      expect((e.line, e.tail, e.head, e.label), expected, reason: source);
    });
    expect(_flow('A ----> B').edges.single.length, 3);
  });

  test('chains, fans, groups and ignored lines', () {
    final graph = _flow('''
A & B --> C & D --> E:::hot; E --> E
subgraph one [第一组]
  direction LR
  F --> G
  subgraph "in ner"
    H
  end
end
one --> A
%% note
classDef hot fill:#f00
linkStyle 0 stroke:red
click A "https://example.com"
''', 'flowchart RL');
    expect(graph.direction, GraphDirection.left);
    expect(_links(graph).join(' '), 'A>C A>D B>C B>D C>E D>E E>E F>G one>A');
    expect(graph.groups['one']!.title, '第一组');
    expect(graph.groups['one']!.direction, GraphDirection.right);
    expect(graph.groups['in ner']!.parent, 'one');
    expect(graph.nodes['H']!.group, 'in ner');
    expect(graph.nodes.containsKey('one'), isFalse);
  });

  test('states nest, and each has its own start and end', () {
    final graph = parseState(
      DiagramSource.read('''
stateDiagram-v2
  state "Long name" as L
  [*] --> L
  L --> Big : go: now
  state Big {
    [*] --> a
    a --> [*]
  }
  note left of L
    skipped --> entirely
  end note
  a : Says this
  state f <<fork>>
'''),
    );
    expect(graph.nodes['L']!.label, 'Long name');
    expect(graph.nodes['a']!.label, 'Says this');
    expect(graph.nodes['f']!.shape, NodeShape.bar);
    expect(_links(graph), [
      '[*]start>L',
      'L>Big:go: now',
      'Big[*]start>a',
      'a>Big[*]end',
    ]);
  });

  test('entities, their attributes and counts', () {
    final graph = parseEntities(
      DiagramSource.read('''
erDiagram
  A ||--o{ B-C : "has many"
  A }|..o| D : x
  A["老师"] {
    int id PK, FK "the key"
    string name
  }
'''),
    );
    expect(graph.nodes['A']!.label, '老师');
    expect(graph.nodes['A']!.sections, [
      [
        ['int', 'id', 'PK, FK the key'],
        ['string', 'name', ''],
      ],
    ]);
    final [first, second] = graph.edges;
    expect((first.to, first.label), ('B-C', 'has many'));
    expect((first.tail, first.head), (EdgeHead.one, EdgeHead.zeroOrMany));
    expect((second.tail, second.head), (EdgeHead.many, EdgeHead.zeroOrOne));
    expect(second.line, EdgeLine.dotted);
  });

  test('classes, their members and relations', () {
    final graph = parseClasses(
      DiagramSource.read('''
classDiagram
  class Box~T~ {
    <<interface>>
    +T item
    +open(int n) List~T~
  }
  Box : -size int
  Box <|-- Crate
  Crate "1" *-- "0..*" Item : holds
  Crate ..|> Thing
  Item --o Bag
  namespace Store {
    class Shelf
  }
  note for Box "skipped"
'''),
    );
    final box = graph.nodes['Box']!;
    expect((box.label, box.tag), ('Box<T>', 'interface'));
    expect(box.sections, [
      [
        ['+T item'],
        ['-size int'],
      ],
      [
        ['+open(int n) List<T>'],
      ],
    ]);
    expect(graph.nodes['Shelf']!.group, 'namespace Store');
    final [extend, hold, realize, bag] = graph.edges;
    expect(extend.tail, EdgeHead.triangle);
    expect(
      (hold.tail, hold.fromLabel, hold.toLabel, hold.label),
      (EdgeHead.diamond, '1', '0..*', 'holds'),
    );
    expect((realize.head, realize.line), (EdgeHead.triangle, EdgeLine.dotted));
    expect((bag.head, bag.to), (EdgeHead.hollowDiamond, 'Bag'));
  });
}
