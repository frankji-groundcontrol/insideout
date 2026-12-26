import '../chrome/loop_focus.dart';
import 'session.dart';

/// Points the dock at the person's latest work once they are signed in, and
/// again when they come to another workspace or lose the one they were in. A
/// page that names its own ids first keeps them; without this every reload left
/// the dock dead until enough pages had been opened.
class DockStart {
  DockStart(this._session, this._focus) {
    _session.addListener(_check);
    _focus.addListener(_check);
    _check();
  }

  final Session _session;
  final LoopFocus _focus;
  (String?, String?, bool) _seen = (null, null, false);

  (String?, String?, bool) get _now =>
      (_session.user?.id, _focus.workspaceId, _focus.nothingYet);

  void _check() {
    final now = _now;
    if (now == _seen) return;
    final left = _seen.$1 != null && _seen.$1 != now.$1;
    _seen = now;
    // Nothing of the last person's stays for the next one.
    if (left) return _focus.clear();
    if (now.$1 != null) _seed(now.$1!, now.$2);
  }

  Future<void> _seed(String user, String? here) async {
    bool moved() => _session.user?.id != user || _focus.workspaceId != here;
    try {
      final api = _session.api;
      final ids = here != null
          ? [here]
          : [for (final w in await api.listWorkspaces()) w.id];
      if (moved()) return;
      if (here == null) _focus.nothingYet = ids.isEmpty;
      for (final id in ids) {
        final (projects, prds) = await (
          api.listProjects(id),
          api.listWorkspacePrds(id),
        ).wait;
        if (moved()) return;
        final open = projects.where((p) => p.access != 'none').firstOrNull;
        // The first one with work in it, else simply the first.
        if (open == null && prds.isEmpty) continue;
        return _fill(id, project: open?.id, prd: prds.firstOrNull?.id);
      }
      if (ids.isNotEmpty) _fill(ids.first);
    } on Object catch (_) {
      // Only a shortcut: the pages still say what failed, and fill it in.
    } finally {
      if (_session.user?.id == user && !moved()) _seen = _now;
    }
  }

  void _fill(String workspace, {String? project, String? prd}) {
    _focus.fill(workspace: workspace, project: project, prd: prd);
    _seen = _now;
  }

  void dispose() {
    _session.removeListener(_check);
    _focus.removeListener(_check);
  }
}
