part of 'client.dart';

/// What a project's coach works with: the check, the lists of changes it
/// suggests, and the person's chats with it.
mixin _PlanVerbs on _ApiCore {
  /// What needs attention in the whole plan.
  Future<List<PlanFinding>> planCheck(String projectId) =>
      _check(projectId, null);

  /// What needs attention in the opened task and its children.
  Future<List<PlanFinding>> planSubtreeCheck(String projectId, String rootId) =>
      _check(projectId, rootId);

  Future<List<PlanFinding>> _check(String projectId, String? rootId) async {
    final res = await _exec(req.getPlanCheck(projectId, rootId: rootId));
    return _parse(
      res,
      (d) => [
        for (final f in (d as Map<String, dynamic>)['findings'] as List)
          PlanFinding.fromJson(f as Map<String, dynamic>),
      ],
    );
  }

  /// The caller's own lists, newest first.
  Future<List<ChangeList>> changeLists(String projectId) async {
    final res = await _exec(req.getChangeLists(projectId));
    return _parse(
      res,
      (d) => [
        for (final l in d as List)
          ChangeList.fromJson(l as Map<String, dynamic>),
      ],
    );
  }

  Future<ChangeList> decideChanges(String listId, List<int> accept) async {
    final res = await _exec(req.postChangeDecision(listId, accept));
    return _parse(res, (d) => ChangeList.fromJson(d as Map<String, dynamic>));
  }

  Future<ChangeList> undoChanges(String listId) async {
    final res = await _exec(req.postChangeUndo(listId));
    return _parse(res, (d) => ChangeList.fromJson(d as Map<String, dynamic>));
  }

  /// The caller's own chats about the project, last used first.
  Future<List<Conversation>> listProjectConversations(
    String projectId, {
    String search = '',
  }) async {
    final res = await _dio.get(
      '/projects/$projectId/conversations',
      queryParameters: {if (search.isNotEmpty) 'q': search},
    );
    return _parse(
      res,
      (d) => [
        for (final c in d as List)
          Conversation.fromJson(c as Map<String, dynamic>),
      ],
    );
  }

  /// Starts a new chat; the server returns the current one if it is still empty.
  Future<Conversation> newProjectConversation(
    String projectId,
    String locale,
  ) async {
    final res = await _exec(req.postProjectConversation(projectId, locale));
    return _parse(res, (d) => Conversation.fromJson(d as Map<String, dynamic>));
  }
}
