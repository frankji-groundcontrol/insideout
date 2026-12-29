import 'models_access.dart';
import 'models_deadline.dart';

/// A message to one person about one page, or their place in a workspace.
class Notice {
  const Notice({
    required this.id,
    required this.kind,
    required this.fromId,
    required this.from,
    required this.to,
    required this.note,
    required this.page,
    required this.pageId,
    required this.title,
    required this.projectId,
    required this.projectName,
    required this.createdAt,
    required this.read,
    this.eventRev = 1,
  });

  final String id;

  /// urgent, finished, assigned, returned, accepted, declined, access_asked,
  /// access_refused, shared, review_asked, review_approved or review_rejected;
  /// about a workspace: made_admin, made_member, workspace_given, removed or
  /// workspace_deleted.
  final String kind;
  final String fromId;

  /// '' for an account that was deleted.
  final String from;
  final String to;

  /// The reason; for accepted and declined, the suggested day.
  final String note;

  /// null for a workspace; its [pageId] is '' when the reader is outside it
  /// now or it is gone.
  final PageKind? page;
  final String pageId;

  /// '' for a page that stays closed to the reader (access_refused).
  final String title;

  /// A task's project; else ''.
  final String projectId;
  final String projectName;
  final String createdAt;
  final bool read;
  final int eventRev;

  /// Where the page opens, '' for nowhere; a task's details stand over the
  /// alerts.
  String get path => switch (page) {
    PageKind.task => '/alerts?task=$pageId',
    PageKind.prd => '/prd/$pageId',
    PageKind.project => '/projects/$pageId',
    null => pageId.isEmpty ? '' : '/workspace/$pageId',
  };

  factory Notice.fromJson(Map<String, dynamic> j) {
    final page = j['page'] as Map<String, dynamic>;
    return Notice(
      id: j['id'] as String,
      kind: j['kind'] as String,
      fromId: j['fromId'] as String,
      from: j['from'] as String,
      to: j['to'] as String,
      note: (j['note'] as String?) ?? '',
      page: PageKind.values.asNameMap()[page['kind']],
      pageId: page['id'] as String,
      title: page['title'] as String,
      projectId: (j['projectId'] as String?) ?? '',
      projectName: (j['projectName'] as String?) ?? '',
      createdAt: j['createdAt'] as String,
      read: j['read'] == true,
      eventRev: (j['eventRev'] as num?)?.toInt() ?? 1,
    );
  }
}

/// GET /alerts: what waits for the reader.
class Alerts {
  const Alerts({
    this.urgent = const [],
    this.late = const [],
    this.lateRead = true,
    this.answers = const [],
    this.quiet = const [],
    this.sent = const [],
    this.asked = const {},
  });

  /// Urgent requests to the reader, open until the task is finished.
  final List<Notice> urgent;

  /// Their own late tasks. [lateRead]: marked as read today.
  final List<DeadlineItem> late;
  final bool lateRead;

  /// Dates that wait for their word.
  final List<DeadlineItem> answers;
  final List<Notice> quiet;

  /// Their own open urgent requests.
  final List<Notice> sent;

  /// Ids of the closed pages they asked for, not answered yet.
  final Set<String> asked;

  /// What greets them until it is marked as read.
  List<Notice> get loud => [
    for (final n in urgent)
      if (!n.read) n,
  ];
  bool get lateLoud => late.isNotEmpty && !lateRead;
  int get loudCount => loud.length + (lateLoud ? 1 : 0);

  /// The number on the bell. A task handed over with a date to agree to
  /// counts once.
  int get count {
    final dates = {for (final i in answers) i.id};
    return loudCount +
        answers.length +
        quiet
            .where(
              (n) =>
                  !n.read &&
                  !(n.kind == 'assigned' && dates.contains(n.pageId)),
            )
            .length;
  }

  /// Changes when something comes, goes, moves or updates in place; not when it is read.
  String get mark => [
    for (final n in [...urgent, ...quiet, ...sent]) '${n.id}:${n.eventRev}',
    for (final i in [...late, ...answers])
      '${i.id} ${i.deadline} ${i.agreement?.suggested} ${i.answer}',
  ].join(',');

  factory Alerts.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) read) => [
      for (final e in (j[key] as List?) ?? const [])
        read(e as Map<String, dynamic>),
    ];
    return Alerts(
      urgent: list('urgent', Notice.fromJson),
      late: list('late', DeadlineItem.fromJson),
      lateRead: j['lateRead'] != false,
      answers: list('answers', DeadlineItem.fromJson),
      quiet: list('quiet', Notice.fromJson),
      sent: list('sent', Notice.fromJson),
      asked: {...?(j['asked'] as List?)?.cast<String>()},
    );
  }
}
