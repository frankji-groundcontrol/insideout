import '../chrome/loop_focus.dart';
import 'session.dart';

/// Points the dock at the person's latest work once they are signed in. A page
/// that names its own ids first keeps them; without this every reload left the
/// dock dead until enough pages had been opened.
class DockStart {
  DockStart(this._session, this._focus) {
    _session.addListener(_check);
    _check();
  }

  final Session _session;
  final LoopFocus _focus;
  String? _asked;

  void _check() {
    final user = _session.user?.id;
    if (user == _asked) return;
    _asked = user;
    if (user != null) _seed(user);
  }

  Future<void> _seed(String user) async {
    try {
      final api = _session.api;
      final workspaces = await api.listWorkspaces();
      if (_session.user?.id != user) return;
      _focus.nothingYet = workspaces.isEmpty;
      if (workspaces.isEmpty) return;
      final id = _focus.workspaceId ?? workspaces.first.id;
      final (projects, prds) = await (
        api.listProjects(id),
        api.listWorkspacePrds(id),
      ).wait;
      if (_session.user?.id != user) return;
      final open = projects.where((p) => p.access != 'none').firstOrNull;
      _focus.fill(workspace: id, project: open?.id, prd: prds.firstOrNull?.id);
    } on Object catch (_) {
      // Only a shortcut: the pages still say what failed, and fill it in.
    }
  }

  void dispose() => _session.removeListener(_check);
}
