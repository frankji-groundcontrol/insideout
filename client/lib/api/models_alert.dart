import 'models_access.dart';
import 'models_deadline.dart';

/// One scalar before/after diff inside a followed_update event detail.
class FollowedFieldDiff {
  const FollowedFieldDiff({this.from, this.to});

  final String? from;
  final String? to;

  factory FollowedFieldDiff.fromJson(Map<String, dynamic> j) =>
      FollowedFieldDiff(from: j['from'] as String?, to: j['to'] as String?);
}

/// Read-time structured payload for a followed_update notice.
class FollowedEventDetail {
  const FollowedEventDetail({
    required this.op,
    this.creatorName = '',
    this.parentId,
    this.parentTitle = '',
    this.viaNodeId,
    this.viaTitle = '',
    this.changes = const {},
  });

  final String op;
  final String creatorName;
  final String? parentId;
  final String parentTitle;
  final String? viaNodeId;
  final String viaTitle;
  final Map<String, FollowedFieldDiff> changes;

  factory FollowedEventDetail.fromJson(Map<String, dynamic> j) =>
      FollowedEventDetail(
        op: (j['op'] as String?) ?? 'update',
        creatorName: (j['creatorName'] as String?) ?? '',
        parentId: j['parentId'] as String?,
        parentTitle: (j['parentTitle'] as String?) ?? '',
        viaNodeId: j['viaNodeId'] as String?,
        viaTitle: (j['viaTitle'] as String?) ?? '',
        changes: {
          for (final e
              in ((j['changes'] as Map<String, dynamic>?) ?? const {}).entries)
            if (e.value is Map<String, dynamic>)
              e.key: FollowedFieldDiff.fromJson(
                e.value as Map<String, dynamic>,
              ),
        },
      );
}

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
    this.eventDetail,
  });

  final String id;
  final String kind;
  final String fromId;
  final String from;
  final String to;
  final String note;
  final PageKind? page;
  final String pageId;
  final String title;
  final String projectId;
  final String projectName;
  final String createdAt;
  final bool read;
  final int eventRev;
  final FollowedEventDetail? eventDetail;

  String get path => switch (page) {
    PageKind.task => '/alerts?task=$pageId',
    PageKind.prd => '/prd/$pageId',
    PageKind.project => '/projects/$pageId',
    null => pageId.isEmpty ? '' : '/workspace/$pageId',
  };

  factory Notice.fromJson(Map<String, dynamic> j) {
    final page = j['page'] as Map<String, dynamic>;
    final rawDetail = j['eventDetail'];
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
      eventDetail: rawDetail is Map<String, dynamic>
          ? FollowedEventDetail.fromJson(rawDetail)
          : null,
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
    this.hiddenFollowedUnread = 0,
    this.sent = const [],
    this.asked = const {},
  });

  final List<Notice> urgent;
  final List<DeadlineItem> late;
  final bool lateRead;
  final List<DeadlineItem> answers;
  final List<Notice> quiet;
  final int hiddenFollowedUnread;
  final List<Notice> sent;
  final Set<String> asked;

  List<Notice> get loud => [
    for (final n in urgent)
      if (!n.read) n,
  ];
  bool get lateLoud => late.isNotEmpty && !lateRead;
  int get loudCount => loud.length + (lateLoud ? 1 : 0);

  List<Notice> get directQuiet => [
    for (final n in quiet)
      if (n.kind != 'followed_update') n,
  ];

  List<Notice> get followedQuiet => [
    for (final n in quiet)
      if (n.kind == 'followed_update') n,
  ];

  /// The number on the bell, including unread followed_update rows hidden
  /// beyond the 50-row display cap.
  int get count {
    final dates = {for (final i in answers) i.id};
    return loudCount +
        answers.length +
        hiddenFollowedUnread +
        quiet
            .where(
              (n) =>
                  !n.read &&
                  !(n.kind == 'assigned' && dates.contains(n.pageId)),
            )
            .length;
  }

  /// Changes when something arrives, updates in place, or hidden count shifts.
  String get mark => [
    'h:$hiddenFollowedUnread',
    for (final n in [...urgent, ...quiet, ...sent])
      '${n.id}:${n.eventRev}:${n.read ? 1 : 0}',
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
      hiddenFollowedUnread: (j['hiddenFollowedUnread'] as num?)?.toInt() ?? 0,
      sent: list('sent', Notice.fromJson),
      asked: {...?(j['asked'] as List?)?.cast<String>()},
    );
  }
}
