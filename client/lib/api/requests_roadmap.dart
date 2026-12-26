import 'requests.dart';

ApiCall patchRoadmapNode(
  String nodeId, {
  String? title,
  String? description,
  String? status,
  String? deadline,
  String? deadlineReason,
  String? acceptance,
  String? ownerId,
  String? completionReason,
  Map<String, String>? base,
}) {
  return ApiCall('PATCH', '/roadmap/$nodeId', {
    'title': ?title,
    'description': ?description,
    'status': ?status,
    'deadline': ?deadline,
    'deadlineReason': ?deadlineReason,
    'acceptance': ?acceptance,
    'ownerId': ?ownerId,
    'completionReason': ?completionReason,
    'base': ?base,
  });
}

/// One side's answer on a node's date: agree, suggest, accept or decline.
ApiCall answerDeadline(
  String nodeId,
  String action,
  String date,
  String note,
) => ApiCall('POST', '/roadmap/$nodeId/deadline', {
  'action': action,
  'date': date,
  'note': note,
});

/// An empty [section] drops the link; without [prdId] the server keeps the
/// linked PRD.
ApiCall patchNodePrd(String nodeId, String section, [String? prdId]) => ApiCall(
  'PATCH',
  '/roadmap/$nodeId',
  {'prdSection': section, 'prdId': ?prdId},
);

ApiCall moveRoadmapNode(
  String nodeId, {
  String? parentId,
  required int position,
}) {
  return ApiCall('POST', '/roadmap/$nodeId/move', {
    'parentId': parentId,
    'position': position,
  });
}

/// What deleting a node would take along (the counts of the 409 below).
ApiCall getRoadmapBranch(String nodeId) =>
    ApiCall('GET', '/roadmap/$nodeId/branch');

/// Deletes a node and its subtree. A subtree with evidence or done or
/// validated nodes answers 409 `roadmap_delete_has_history` with the counts;
/// [force] accepts that loss.
ApiCall deleteRoadmapNode(String nodeId, {bool force = false}) =>
    ApiCall('DELETE', '/roadmap/$nodeId${force ? '?force=true' : ''}');

/// Makes [nodeId] wait on [dependsOnId]; the server answers the node view.
/// It refuses a link to the node itself (400 `dependency_self`), to its own
/// ancestor or descendant (409 `dependency_in_tree`) and one that closes a
/// loop (409 `dependency_cycle`).
ApiCall postRoadmapDependency(String nodeId, String dependsOnId) => ApiCall(
  'POST',
  '/roadmap/$nodeId/dependencies',
  {'dependsOnId': dependsOnId},
);

ApiCall deleteRoadmapDependency(String nodeId, String dependsOnId) =>
    ApiCall('DELETE', '/roadmap/$nodeId/dependencies/$dependsOnId');

/// Hands a node to a workspace member, on the record (an assignment row and
/// a feed update); the server answers the node view.
ApiCall delegateRoadmapNode(String nodeId, String toUserId, String note) =>
    ApiCall('POST', '/roadmap/$nodeId/delegate', {
      'toUserId': toUserId,
      'note': note,
    });

/// The current owner returns the node to whoever delegated it.
ApiCall handBackRoadmapNode(String nodeId, String note) =>
    ApiCall('POST', '/roadmap/$nodeId/handback', {'note': note});

/// Drafts sub-tasks with the AI, in [locale]. Nothing is written: the answer
/// `{children: [{title, description?}]}` goes to [confirmExpandRoadmapNode].
ApiCall expandRoadmapNode(String nodeId, [String? locale]) =>
    ApiCall.slow('POST', '/roadmap/$nodeId/expand', {'locale': ?locale});

/// Writes the [children] a person confirmed from the draft under the node
/// (`/expand` only drafts); the server answers 201 with the created nodes.
ApiCall confirmExpandRoadmapNode(
  String nodeId,
  List<Map<String, dynamic>> children,
) => ApiCall('POST', '/roadmap/$nodeId/expand/confirm', {'children': children});
