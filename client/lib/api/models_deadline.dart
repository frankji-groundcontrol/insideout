/// Where a due date stands between the person in charge of a task and whoever
/// can change what it hangs from. Every date is a YYYY-MM-DD day.
class DeadlineAgreement {
  const DeadlineAgreement({
    this.byId,
    this.by = '',
    this.agreed = false,
    this.waits = false,
    this.maySet = true,
    this.first,
    this.suggested,
    this.suggestedById,
    this.suggestedBy = '',
    this.note = '',
    this.answer = '',
  });

  /// Who gave the date.
  final String? byId;
  final String by;
  final bool agreed;

  /// The other side has yet to agree.
  final bool waits;

  /// The reader moves the date themselves; else they suggest another.
  final bool maySet;

  /// The first date both sides agreed on.
  final String? first;
  final String? suggested;
  final String? suggestedById;
  final String suggestedBy;

  /// Why it was last moved, or another date suggested.
  final String note;

  /// What waits for the reader: `agree` to the date, `decide` on the
  /// suggested one, or nothing.
  final String answer;

  static DeadlineAgreement? maybe(Object? j) => j is Map<String, dynamic>
      ? DeadlineAgreement(
          byId: j['byId'] as String?,
          by: (j['by'] as String?) ?? '',
          agreed: (j['agreed'] as bool?) ?? false,
          waits: (j['waits'] as bool?) ?? false,
          maySet: (j['maySet'] as bool?) ?? true,
          first: j['first'] as String?,
          suggested: j['suggested'] as String?,
          suggestedById: j['suggestedById'] as String?,
          suggestedBy: (j['suggestedBy'] as String?) ?? '',
          note: (j['note'] as String?) ?? '',
          answer: (j['answer'] as String?) ?? '',
        )
      : null;
}

/// One unfinished task the reader manages (GET /deadlines).
class DeadlineItem {
  const DeadlineItem({
    required this.id,
    required this.title,
    required this.status,
    required this.projectId,
    required this.projectName,
    this.path = const [],
    this.inChargeId,
    this.inCharge = '',
    this.deadline,
    this.daysLeft,
    this.agreement,
  });

  final String id;
  final String title;
  final String status;
  final String projectId;
  final String projectName;

  /// The titles above the task, outermost first.
  final List<String> path;
  final String? inChargeId;
  final String inCharge;
  final String? deadline;
  final int? daysLeft;
  final DeadlineAgreement? agreement;

  /// What the task's date waits for from the reader; '' for nothing.
  String get answer => agreement?.answer ?? '';

  factory DeadlineItem.fromJson(Map<String, dynamic> j) => DeadlineItem(
    id: j['id'] as String,
    title: j['title'] as String,
    status: j['status'] as String,
    projectId: j['projectId'] as String,
    projectName: j['projectName'] as String,
    path: [
      for (final a in (j['path'] as List?) ?? const [])
        (a as Map<String, dynamic>)['title'] as String,
    ],
    inChargeId: j['inChargeId'] as String?,
    inCharge: (j['inCharge'] as String?) ?? '',
    deadline: j['deadline'] as String?,
    daysLeft: j['daysLeft'] as int?,
    agreement: DeadlineAgreement.maybe(j['agreement']),
  );
}
