import 'requests.dart';

ApiCall postPrdRevision(String id, {String? note}) {
  return ApiCall(
    'POST',
    '/prds/$id/revisions',
    note == null ? null : {'note': note},
  );
}

ApiCall postRestoreRevision(String id, int revision) =>
    ApiCall('POST', '/prds/$id/revisions/$revision/restore');

/// [readAt] is the updatedAt of the PRD a decision is about: the server answers
/// 409 `prd_changed` when it changed since.
ApiCall postPrdStatus(String id, String status, [String? readAt]) => ApiCall(
  'POST',
  '/prds/$id/status',
  {'status': status, 'updatedAt': ?readAt},
);

ApiCall postPrdRejection(String id, String reason, [String? readAt]) => ApiCall(
  'POST',
  '/prds/$id/status',
  {'status': 'rejected', 'reason': reason, 'updatedAt': ?readAt},
);

ApiCall getPrdContents(String id) => ApiCall('GET', '/prds/$id/contents');

ApiCall deletePrd(String id) => ApiCall('DELETE', '/prds/$id');

/// [projectId] null takes the PRD out of its project.
ApiCall postPrdMove(String id, String? projectId) =>
    ApiCall('POST', '/prds/$id/move', {'projectId': projectId});
