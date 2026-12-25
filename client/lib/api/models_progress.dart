import 'models_my_roadmap.dart';
import 'models_prd_link.dart';

class ProgressItem {
  ProgressItem({
    required this.id,
    required this.title,
    required this.status,
    this.deadline,
    this.pressure,
    this.acceptance = '',
    this.ownerName = '',
    this.waitsOn = const [],
    this.prd,
  });

  final String id;
  final String title;
  final String status;
  final String? deadline;
  final String? pressure;

  /// The PRD section it comes from, for a reader who can open the PRD.
  final PrdLink? prd;

  /// What done means for this item, and who owns it (empty when unset).
  final String acceptance;
  final String ownerName;

  /// The unfinished nodes this item waits on (empty when ready).
  final List<RoadmapLink> waitsOn;

  factory ProgressItem.fromJson(Map<String, dynamic> j) => ProgressItem(
    id: j['id'] as String,
    title: j['title'] as String,
    status: j['status'] as String,
    deadline: j['deadline'] as String?,
    pressure: j['pressure'] as String?,
    acceptance: (j['acceptance'] as String?) ?? '',
    ownerName: (j['ownerName'] as String?) ?? '',
    waitsOn: roadmapLinks(j['waitsOn']),
    prd: PrdLink.maybe(j['prd']),
  );
}

class RoadmapProgress {
  RoadmapProgress({
    required this.now,
    required this.needsDeadline,
    required this.next,
    required this.doneCount,
    this.doneItems = const [],
  });

  final List<ProgressItem> now;
  final List<ProgressItem> needsDeadline;
  final List<ProgressItem> next;
  final int doneCount;

  /// The finished leaves with their acceptance and owner, so Done answers
  /// what was finished and by whom, not only how many.
  final List<ProgressItem> doneItems;

  factory RoadmapProgress.fromJson(Map<String, dynamic> j) => RoadmapProgress(
    now: ((j['now'] as List?) ?? const [])
        .map((e) => ProgressItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    needsDeadline: ((j['needsDeadline'] as List?) ?? const [])
        .map((e) => ProgressItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    next: ((j['next'] as List?) ?? const [])
        .map((e) => ProgressItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    doneCount: (j['doneCount'] as num?)?.toInt() ?? 0,
    doneItems: ((j['doneItems'] as List?) ?? const [])
        .map((e) => ProgressItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}
