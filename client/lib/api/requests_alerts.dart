import 'requests.dart';

/// [id]: an alert, or `late`, or `quiet`.
ApiCall postAlertRead(String id) => ApiCall('POST', '/alerts/$id/read');

/// Answers a request for access, alert [id], with "not now".
ApiCall postAccessRefuse(String id) => ApiCall('POST', '/alerts/$id/refuse');

ApiCall postUrgent(String nodeId, String reason) =>
    ApiCall('POST', '/roadmap/$nodeId/urgent', {'reason': reason});

ApiCall deleteUrgent(String nodeId) =>
    ApiCall('DELETE', '/roadmap/$nodeId/urgent');
