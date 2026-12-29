import 'requests.dart';

/// [id]: an alert, or `late`.
/// Optional [eventRev] refuses acknowledging a newer update on the same row.
ApiCall postAlertRead(String id, {int? eventRev}) => ApiCall(
  'POST',
  eventRev == null ? '/alerts/$id/read' : '/alerts/$id/read?rev=$eventRev',
);

/// Scoped CAS bulk read for either `direct` or `followed_update`.
ApiCall postAlertsReadBatch(
  String kind,
  List<({String id, int eventRev})> items,
) => ApiCall('POST', '/alerts/read', {
  'kind': kind,
  'items': [
    for (final it in items) {'id': it.id, 'eventRev': it.eventRev},
  ],
});

/// Answers a request for access, alert [id], with "not now".
ApiCall postAccessRefuse(String id) => ApiCall('POST', '/alerts/$id/refuse');

ApiCall postUrgent(String nodeId, String reason) =>
    ApiCall('POST', '/roadmap/$nodeId/urgent', {'reason': reason});

ApiCall deleteUrgent(String nodeId) =>
    ApiCall('DELETE', '/roadmap/$nodeId/urgent');
