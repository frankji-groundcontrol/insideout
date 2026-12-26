import 'dart:async';

import 'package:flutter/foundation.dart';

/// Last product-loop coordinates so the bottom dock can move between
/// Ideas, Version, Commit, Roadmap, and Evidence without new routes.
///
/// Pages seed the ids from `initState` or after loading. The dock hears of a
/// change once the running build is over, so no page has to ask for it.
class LoopFocus extends ChangeNotifier {
  String? workspaceId;
  String? projectId;
  String? prdId;

  /// Whether the project's working version has a human commit. Null until a
  /// page that loaded the project says so.
  bool? prdCommitted;

  /// Seeded project per workspace, so a dock tap on a workspace route resolves
  /// to that workspace's project instead of whichever project loaded last.
  final Map<String, String> projectByWorkspace = {};

  /// Bumped when the dock's Evidence step is tapped while its destination is
  /// already on screen. The evidence page listens and scroll-highlights its
  /// section, so the tap gives feedback instead of silently re-pushing the
  /// same route.
  int evidencePulse = 0;

  var _telling = false;
  var _disposed = false;

  void _changed() {
    if (_telling) return;
    _telling = true;
    scheduleMicrotask(() {
      _telling = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void pulseEvidence() {
    evidencePulse++;
    notifyListeners();
  }

  /// Bumped when the dock's Capture/Ideas step is tapped while the ideas
  /// wall is already on screen. The wall listens and scroll-highlights its
  /// capture bar, so the tap gives feedback instead of dead-tapping.
  int ideasPulse = 0;

  void pulseIdeas() {
    ideasPulse++;
    notifyListeners();
  }

  void rememberWorkspace(String id) {
    if (workspaceId == id) return;
    workspaceId = id;
    _changed();
  }

  void rememberProject(String id, {String? workspaceId, bool? prdCommitted}) {
    projectId = id;
    if (workspaceId != null) {
      this.workspaceId = workspaceId;
      projectByWorkspace[workspaceId] = id;
    }
    if (prdCommitted != null) this.prdCommitted = prdCommitted;
    _changed();
  }

  /// True for someone without a workspace: the dock has nowhere to lead yet.
  bool get nothingYet => _nothingYet && workspaceId == null;
  bool _nothingYet = false;
  set nothingYet(bool value) {
    if (_nothingYet == value) return;
    _nothingYet = value;
    _changed();
  }

  /// Fills in what no page has named yet.
  void fill({required String workspace, String? project, String? prd}) {
    workspaceId ??= workspace;
    if (workspaceId != workspace) return;
    projectId ??= project;
    if (project != null) {
      projectByWorkspace.putIfAbsent(workspace, () => project);
    }
    prdId ??= prd;
    _changed();
  }

  /// [id] is deleted or left: no step may lead into it.
  void forgetWorkspace(String id) {
    projectByWorkspace.remove(id);
    if (workspaceId != id) return;
    workspaceId = projectId = prdId = prdCommitted = null;
    _changed();
  }

  String? projectFor(String workspaceId) => projectByWorkspace[workspaceId];

  void rememberPrd(String id, {bool? committed}) {
    // A different PRD has not been checked yet, so the previous answer
    // must not keep marking Commit.
    if (prdId != id || committed != null) prdCommitted = committed;
    prdId = id;
    _changed();
  }

  /// [id] is deleted: no step may lead to it.
  void forgetPrd(String id) {
    if (prdId != id) return;
    prdId = prdCommitted = null;
    _changed();
  }

  void clear() {
    workspaceId = null;
    projectId = null;
    prdId = null;
    prdCommitted = null;
    _nothingYet = false;
    projectByWorkspace.clear();
    notifyListeners();
  }
}
