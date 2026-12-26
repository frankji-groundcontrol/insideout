import 'requests.dart';

ApiCall getPlanCheck(String projectId, {String? rootId}) => ApiCall(
  'GET',
  '/projects/$projectId/check'
      '${rootId == null ? '' : '?root=${Uri.encodeQueryComponent(rootId)}'}',
);

ApiCall getChangeLists(String projectId) =>
    ApiCall('GET', '/projects/$projectId/changes');

/// [accept] holds the places of the ticked changes; none turns the list down.
ApiCall postChangeDecision(String listId, List<int> accept) =>
    ApiCall('POST', '/changes/$listId/decision', {'accept': accept});

ApiCall postChangeUndo(String listId) =>
    ApiCall('POST', '/changes/$listId/undo');

ApiCall postProjectConversation(String projectId, String locale) =>
    ApiCall('POST', '/projects/$projectId/conversations', {'locale': locale});
