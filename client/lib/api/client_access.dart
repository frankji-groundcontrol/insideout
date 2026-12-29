part of 'client.dart';

/// Who can open a page, and who owns the workspace. The page verbs need
/// manage on the page.
mixin _AccessVerbs on _ApiCore {
  Future<PageAccess> pageAccess(PageKind kind, String id) async => _parse(
    await _exec(req.getPageAccess(kind, id)),
    (d) => PageAccess.fromJson(d as Map<String, dynamic>),
  );

  /// Stops a page following the one above it, or lets it follow again.
  Future<void> restrictPage(PageKind kind, String id, bool restricted) async {
    await _parse(
      await _exec(req.patchPageAccess(kind, id, restricted)),
      (d) => d,
    );
  }

  /// Gives [userId] a level on the page, in place of the one it gave them.
  /// When [noticeId] is given, the server refuses with 409 if that
  /// `access_asked` request was already answered concurrently.
  Future<void> sharePage(
    PageKind kind,
    String id,
    String userId,
    PageGrant grant, {
    String? noticeId,
  }) async {
    await _parse(
      await _exec(req.putPageGrant(kind, id, userId, grant, noticeId: noticeId)),
      (d) => d,
    );
  }

  Future<void> unsharePage(PageKind kind, String id, String userId) async {
    await _parse(await _exec(req.deletePageGrant(kind, id, userId)), (d) => d);
  }

  /// Hands the workspace to another member; the caller stays a manager.
  Future<void> transferWorkspace(String id, String userId) async {
    await _parse(await _exec(req.postTransferWorkspace(id, userId)), (d) => d);
  }

  /// Gives the workspace a new code; the old one stops working.
  Future<void> renewWorkspaceCode(String id) async {
    await _parse(await _exec(req.postRenewWorkspaceCode(id)), (d) => d);
  }
}
