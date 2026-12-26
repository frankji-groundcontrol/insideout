part of 'client.dart';

/// PRD, revision, commit, export and Coach-conversation verbs.
mixin _PrdVerbs on _ApiCore {
  Future<Prd> getPrd(String id) async {
    final res = await _dio.get('/prds/$id');
    return _parse(res, (d) => Prd.fromJson(d as Map<String, dynamic>));
  }

  Future<Prd> updatePrd(
    String id, {
    String? title,
    Map<String, String>? sections,
  }) async {
    final res = await _dio.patch(
      '/prds/$id',
      data: {
        if (title != null) 'title': title,
        if (sections != null) 'sections': sections,
      },
    );
    return _parse(res, (d) => Prd.fromJson(d as Map<String, dynamic>));
  }

  Future<List<PrdCommit>> listPrdCommits(String id) async {
    final res = await _dio.get('/prds/$id/commits');
    return _parse(
      res,
      (d) => (d as List)
          .map((e) => PrdCommit.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<PrdCommit> commitPrd(
    String id, {
    required String name,
    required String audience,
    String summary = '',
    List<String>? unresolved,
    String note = '',
  }) async {
    final res = await _dio.post(
      '/prds/$id/commit',
      data: {
        'name': name,
        'primaryAudience': audience,
        'changeSummary': summary,
        'unresolved': unresolved ?? const [],
        'decisionNote': note,
      },
    );
    return _parse(res, (d) => PrdCommit.fromJson(d as Map<String, dynamic>));
  }

  Future<PrdReadiness> prdReadiness(String id) async {
    final res = await _dio.get('/prds/$id/readiness');
    return _parse(res, (d) => PrdReadiness.fromJson(d as Map<String, dynamic>));
  }

  Future<List<PrdRevision>> listRevisions(String id) async {
    final res = await _dio.get('/prds/$id/revisions');
    return _parse(
      res,
      (d) => (d as List)
          .map((e) => PrdRevision.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<void> createRevision(String id, {String? note}) async {
    await _parse(await _exec(req.postPrdRevision(id, note: note)), (d) => d);
  }

  /// Makes the text of a revision the PRD's again; the answer is the PRD.
  Future<Prd> restoreRevision(String id, int revision) async {
    final res = await _exec(req.postRestoreRevision(id, revision));
    return _parse(res, (d) => Prd.fromJson(d as Map<String, dynamic>));
  }

  Future<String> exportPrd(
    String id,
    String format, {
    String? audience,
    String? locale,
  }) async {
    final params = exportQueryParams(
      format,
      audience: audience,
      locale: locale,
    );
    final res = await _dio.get('/prds/$id/export', queryParameters: params);
    if (res.statusCode != null && res.statusCode! >= 400) {
      throw toApiError(
        res.statusCode,
        res.data is Map<String, dynamic>
            ? res.data as Map<String, dynamic>
            : {},
      );
    }
    return res.data.toString();
  }

  /// What the caller told the coach about a PRD, and the reviewer's findings.
  Future<PrdCoaching> prdCoaching(String prdId) async {
    final res = await _dio.get('/prds/$prdId/coaching');
    return _parse(res, (d) => PrdCoaching.fromJson(d as Map<String, dynamic>));
  }

  /// Decides on one finding: "fixing" or "kept".
  Future<PrdCoaching> answerFinding(
    String prdId,
    String findingId,
    String status,
  ) async {
    final res = await _dio.post(
      '/prds/$prdId/findings/$findingId',
      data: {'status': status},
    );
    return _parse(res, (d) => PrdCoaching.fromJson(d as Map<String, dynamic>));
  }

  Future<Conversation?> conversationForPrd(String prdId) async {
    final res = await _dio.get('/prds/$prdId/conversation');
    if (res.statusCode == 404) return null;
    return _parse(res, (d) => Conversation.fromJson(d as Map<String, dynamic>));
  }

  /// The caller's coach conversation on the PRD, started if they have none.
  /// [locale] is the language the coach speaks in it — the app locale.
  Future<Conversation> startPrdConversation(String prdId, String locale) async {
    final res = await _exec(req.postPrdConversation(prdId, locale));
    return _parse(res, (d) => Conversation.fromJson(d as Map<String, dynamic>));
  }

  /// Confirms the coach's proposed stage; the answer is the conversation
  /// with the stage written and the proposal cleared.
  Future<Conversation> confirmConversationStage(
    String conversationId,
    String stage,
  ) async {
    final res = await _exec(req.postConversationStage(conversationId, stage));
    return _parse(res, (d) => Conversation.fromJson(d as Map<String, dynamic>));
  }

  /// Declines the coach's proposed stage (rv4-CLOSE-03); the answer is the
  /// conversation with the proposal, and what was parked with it, cleared.
  Future<Conversation> declineConversationStage(
    String conversationId,
    String stage,
  ) async {
    final res = await _dio.post(
      '/conversations/$conversationId/stage/decline',
      data: {'stage': stage},
    );
    return _parse(res, (d) => Conversation.fromJson(d as Map<String, dynamic>));
  }

  Future<Conversation> getConversation(String id) async {
    final res = await _exec(req.getConversation(id));
    return _parse(res, (d) => Conversation.fromJson(d as Map<String, dynamic>));
  }

  /// The caller's own chats on the PRD, last used first.
  Future<List<Conversation>> listConversations(
    String prdId, {
    String search = '',
  }) async {
    final res = await _dio.get(
      '/prds/$prdId/conversations',
      queryParameters: {if (search.isNotEmpty) 'q': search},
    );
    return _parse(
      res,
      (d) => (d as List)
          .map((e) => Conversation.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Starts a new chat; the server returns the current one if it is still empty.
  Future<Conversation> newConversation(String prdId, String locale) async {
    final res = await _exec(req.postNewConversation(prdId, locale));
    return _parse(res, (d) => Conversation.fromJson(d as Map<String, dynamic>));
  }

  /// Names the chat; an empty [title] returns to its first message.
  Future<Conversation> renameConversation(String id, String title) async {
    final res = await _exec(req.patchConversation(id, title));
    return _parse(res, (d) => Conversation.fromJson(d as Map<String, dynamic>));
  }

  Future<void> deleteConversation(String id) async {
    await _parse(await _exec(req.deleteConversation(id)), (d) => d);
  }

  /// Puts back the text the coach replaced; the answer is the PRD after it.
  Future<Prd> undoPrdWrite(String conversationId, String writeId) async {
    final res = await _exec(req.postUndoPrdWrite(conversationId, writeId));
    return _parse(res, (d) => Prd.fromJson(d as Map<String, dynamic>));
  }

  Future<List<ChatMessage>> listMessages(String conversationId) async {
    final res = await _dio.get('/conversations/$conversationId/messages');
    return _parse(
      res,
      (d) => (d as List)
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Stores a JPEG for a message still to be sent in the chat.
  Future<MessageImage> uploadChatImage(
    String conversationId,
    Uint8List jpeg,
  ) async {
    final res = await _dio.post(
      '/conversations/$conversationId/images',
      data: jpeg,
      options: Options(contentType: 'image/jpeg'),
    );
    return _parse(res, (d) => MessageImage.fromJson(d as Map<String, dynamic>));
  }

  Future<Uint8List> chatImage(String conversationId, String imageId) async {
    final res = await _dio.get(
      '/conversations/$conversationId/images/$imageId',
      options: Options(responseType: ResponseType.bytes),
    );
    return _parse(res, (d) => d as Uint8List);
  }

  Future<Prd> updatePrdStatus(
    String id,
    String status, [
    String? readAt,
  ]) async {
    final res = await _exec(req.postPrdStatus(id, status, readAt));
    return _parse(res, (d) => Prd.fromJson(d as Map<String, dynamic>));
  }

  /// Rejects it and tells the author why.
  Future<Prd> rejectPrd(String id, String reason, [String? readAt]) async {
    final res = await _exec(req.postPrdRejection(id, reason, readAt));
    return _parse(res, (d) => Prd.fromJson(d as Map<String, dynamic>));
  }

  Future<PrdContents> prdContents(String id) async {
    final res = await _exec(req.getPrdContents(id));
    return _parse(res, (d) => PrdContents.fromJson(d as Map<String, dynamic>));
  }

  Future<void> deletePrd(String id) async {
    await _parse(await _exec(req.deletePrd(id)), (d) => d);
  }

  Future<Prd> movePrd(String id, String? projectId) async {
    final res = await _exec(req.postPrdMove(id, projectId));
    return _parse(res, (d) => Prd.fromJson(d as Map<String, dynamic>));
  }

  /// Drafts the roadmap: `{tree}`, plus `projectId` only for a linked PRD.
  /// Nothing is written until [confirmBuildFromPrd].
  Future<Map<String, dynamic>> buildFromPrd(String id, String locale) async {
    final res = await _exec(req.postPrdBuild(id, locale));
    return _parse(res, (d) => d as Map<String, dynamic>);
  }

  /// Persists a drafted [tree]: `{projectId, nodeCount}`.
  Future<Map<String, dynamic>> confirmBuildFromPrd(
    String id,
    Map<String, dynamic> tree, {
    int? expectedCount,
    bool force = false,
  }) async {
    final res = await _exec(
      req.postPrdBuildConfirm(
        id,
        tree,
        expectedCount: expectedCount,
        force: force,
      ),
    );
    return _parse(res, (d) => d as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> prdView(
    String id,
    String audience, {
    String? locale,
  }) async {
    final res = await _dio.get(
      '/prds/$id/view',
      queryParameters: {'audience': audience, 'locale': ?locale},
    );
    return _parse(res, (d) => d as Map<String, dynamic>);
  }
}
