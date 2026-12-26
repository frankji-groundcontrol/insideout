/// One thing the server's check finds in a plan (GET /projects/{pid}/check).
class PlanFinding {
  const PlanFinding({
    required this.kind,
    required this.id,
    required this.title,
    this.inCharge = '',
    this.daysLeft,
    this.waitsOn = const [],
  });

  /// late, blocked, prd_changed, undated or no_owner.
  final String kind;
  final String id;
  final String title;
  final String inCharge;
  final int? daysLeft;

  /// What holds it up. A task the reader may not open has no title, but the
  /// name of whom to ask.
  final List<({String title, String askName})> waitsOn;

  factory PlanFinding.fromJson(Map<String, dynamic> j) => PlanFinding(
    kind: j['kind'] as String,
    id: j['id'] as String,
    title: j['title'] as String,
    inCharge: j['inCharge'] as String? ?? '',
    daysLeft: (j['daysLeft'] as num?)?.toInt(),
    waitsOn: [
      for (final w in (j['waitsOn'] as List?) ?? const [])
        (
          title: (w as Map)['title'] as String? ?? '',
          askName: w['ownerName'] as String? ?? '',
        ),
    ],
  );
}

/// One change to a plan that the coach or the person's own agent suggests.
class PlanChange {
  const PlanChange({
    required this.action,
    required this.reason,
    this.ref = '',
    this.taskId = '',
    this.parentId = '',
    this.onId = '',
    this.title,
    this.description,
    this.acceptance,
    this.deadline,
    this.ownerId,
    this.status,
    this.prdSection,
    this.source = const {},
    this.accepted,
  });

  /// add, edit, move, wait, unwait or remove.
  final String action;
  final String reason;

  /// What the list calls a task it adds; [taskId], [parentId] and [onId] hold a
  /// task's id or such a name.
  final String ref;
  final String taskId;
  final String parentId;
  final String onId;

  /// Null leaves it alone, empty clears it.
  final String? title;
  final String? description;
  final String? acceptance;
  final String? deadline;
  final String? ownerId;
  final String? status;
  final String? prdSection;

  /// `kind` (prd, task or said), and `section`, `taskId`, `quote`, `checked`.
  final Map<String, dynamic> source;

  /// Null until the list is decided.
  final bool? accepted;

  factory PlanChange.fromJson(Map<String, dynamic> j) => PlanChange(
    action: j['action'] as String,
    reason: j['reason'] as String? ?? '',
    ref: j['ref'] as String? ?? '',
    taskId: j['taskId'] as String? ?? '',
    parentId: j['parentId'] as String? ?? '',
    onId: j['onId'] as String? ?? '',
    title: j['title'] as String?,
    description: j['description'] as String?,
    acceptance: j['acceptance'] as String?,
    deadline: j['deadline'] as String?,
    ownerId: j['ownerId'] as String?,
    status: j['status'] as String?,
    prdSection: j['prdSection'] as String?,
    source: j['source'] as Map<String, dynamic>? ?? const {},
    accepted: j['accepted'] as bool?,
  );
}

/// A list of suggested changes; only the person it was made for sees it.
class ChangeList {
  const ChangeList({
    required this.id,
    required this.state,
    required this.changes,
    this.summary = '',
    this.titles = const {},
    this.people = const {},
    this.decidedAt,
  });

  final String id;
  final DateTime? decidedAt;

  /// open, accepted, rejected or undone.
  final String state;
  final String summary;
  final List<PlanChange> changes;

  /// Tasks and people the changes name, by id.
  final Map<String, String> titles;
  final Map<String, String> people;

  bool get open => state == 'open';

  /// The list a person may still want to take back: the one of [lists] they
  /// decided last, if they accepted it within the week before [now].
  static ChangeList? undoable(List<ChangeList> lists, DateTime now) {
    ChangeList? last;
    for (final l in lists) {
      final at = l.decidedAt;
      if (at != null && !(last?.decidedAt?.isAfter(at) ?? false)) last = l;
    }
    return last?.state == 'accepted' &&
            now.difference(last!.decidedAt!) < const Duration(days: 7)
        ? last
        : null;
  }

  int get made => changes.where((c) => c.accepted == true).length;

  /// What a change calls a task: its title, or that of the one the list adds.
  String? nameOf(String id) =>
      titles[id] ??
      (id.isEmpty
          ? null
          : changes.where((c) => c.ref == id).firstOrNull?.title);

  /// The places of the added tasks that change [at] cannot do without.
  Iterable<int> needs(int at) {
    final c = changes[at];
    return [
      for (final (i, other) in changes.indexed)
        if (other.ref.isNotEmpty &&
            {c.taskId, c.parentId, c.onId}.contains(other.ref))
          i,
    ];
  }

  /// [ticked] once [at] is ticked or not: an added task brings what it hangs
  /// from, and takes along what hangs from it.
  Set<int> tick(Set<int> ticked, int at, bool on) {
    final next = {...ticked};
    void turn(int i) {
      if (on ? !next.add(i) : !next.remove(i)) return;
      if (on) return needs(i).forEach(turn);
      for (var j = 0; j < changes.length; j++) {
        if (needs(j).contains(i)) turn(j);
      }
    }

    turn(at);
    return next;
  }

  factory ChangeList.fromJson(Map<String, dynamic> j) => ChangeList(
    id: j['id'] as String,
    state: j['state'] as String,
    summary: j['summary'] as String? ?? '',
    changes: [
      for (final c in j['changes'] as List)
        PlanChange.fromJson(c as Map<String, dynamic>),
    ],
    titles: (j['titles'] as Map?)?.cast<String, String>() ?? const {},
    people: (j['people'] as Map?)?.cast<String, String>() ?? const {},
    decidedAt: DateTime.tryParse(j['decidedAt'] as String? ?? ''),
  );
}
