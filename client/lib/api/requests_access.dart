import 'models_access.dart';
import 'requests.dart';

String _access(PageKind kind, String id) => '/${kind.path}/$id/access';

String _grant(PageKind kind, String id, String user) =>
    '${_access(kind, id)}/$user';

ApiCall getPageAccess(PageKind kind, String id) =>
    ApiCall('GET', _access(kind, id));

ApiCall patchPageAccess(PageKind kind, String id, bool restricted) =>
    ApiCall('PATCH', _access(kind, id), {'restricted': restricted});

ApiCall putPageGrant(
  PageKind kind,
  String id,
  String user,
  PageGrant grant, {
  String? noticeId,
}) => ApiCall('PUT', _grant(kind, id, user), {
  'level': grant.level,
  'below': grant.below,
  if (noticeId != null) 'noticeId': noticeId,
});

ApiCall deletePageGrant(PageKind kind, String id, String user) =>
    ApiCall('DELETE', _grant(kind, id, user));

ApiCall postTransferWorkspace(String id, String userId) =>
    ApiCall('POST', '/workspaces/$id/transfer', {'userId': userId});

ApiCall postRenewWorkspaceCode(String id) =>
    ApiCall('POST', '/workspaces/$id/code');

String _ask(PageKind kind, String id) => '${_access(kind, id)}/ask';

ApiCall postAccessAsk(PageKind kind, String id, String note) =>
    ApiCall('POST', _ask(kind, id), {'note': note});
