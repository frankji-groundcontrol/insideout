import 'package:flutter/foundation.dart';

/// Last product-loop coordinates so the bottom dock can move between
/// Ideas, Version, Commit, Roadmap, and Evidence without new routes.
///
/// Setters are silent: pages seed IDs from `initState` during the first
/// build, and the dock reads the values on tap.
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

  void rememberWorkspace(String id, {bool notify = false}) {
    final changed = workspaceId != id;
    workspaceId = id;
    if (notify && changed) notifyListeners();
  }

  void rememberProject(
    String id, {
    String? workspaceId,
    bool? prdCommitted,
    bool notify = false,
  }) {
    var changed = projectId != id;
    projectId = id;
    if (workspaceId != null) {
      if (this.workspaceId != workspaceId) changed = true;
      this.workspaceId = workspaceId;
      if (projectByWorkspace[workspaceId] != id) changed = true;
      projectByWorkspace[workspaceId] = id;
    }
    if (prdCommitted != null && this.prdCommitted != prdCommitted) {
      this.prdCommitted = prdCommitted;
      notifyListeners();
    } else if (notify && changed) {
      notifyListeners();
    }
  }

  String? projectFor(String workspaceId) => projectByWorkspace[workspaceId];

  void rememberPrd(String id, {bool? committed}) {
    final same = prdId == id;
    prdId = id;
    // A different PRD has not been checked yet, so the previous answer
    // must not keep marking Commit.
    if (!same && committed == null && prdCommitted != null) {
      prdCommitted = null;
      notifyListeners();
    } else if (committed != null && prdCommitted != committed) {
      prdCommitted = committed;
      notifyListeners();
    }
  }

  void clear() {
    workspaceId = null;
    projectId = null;
    prdId = null;
    prdCommitted = null;
    projectByWorkspace.clear();
    notifyListeners();
  }
}
