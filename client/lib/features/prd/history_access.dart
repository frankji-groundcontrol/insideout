import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/loop_focus.dart';
import '../../session/session.dart';

/// Page management alone grants neither of the history writes. The server
/// checks workspace membership and the corresponding rule again on every POST.
enum HistoryAction {
  snapshot,
  commit;

  bool allowed(String userId, Prd prd, {String? role}) =>
      prd.authorId == userId || (this == commit && role == 'admin');

  Future<bool> _check(Session session, Prd prd, String? userId) async {
    if (userId == null) return false;
    if (allowed(userId, prd)) return true;
    if (this == snapshot || prd.access != 'manage') return false;
    final workspace = await session.api.getWorkspace(prd.workspaceId);
    return allowed(userId, prd, role: workspace.myRole);
  }
}

/// Tells the dock where [prd] belongs, so its steps work on a page that was
/// opened by its address.
void rememberPrdPlace(LoopFocus focus, Prd prd) {
  focus.rememberWorkspace(prd.workspaceId, notify: true);
  if (prd.projectId case final project?) {
    focus.rememberProject(project, workspaceId: prd.workspaceId, notify: true);
  }
}

/// Load the PRD and the permissions alongside the history. A slow or failed
/// lookup must not prevent a reader from inspecting the versions they can
/// already see: [builder] gets false, and a null PRD, until they are known.
class HistoryAccess extends StatelessWidget {
  const HistoryAccess({
    super.key,
    required this.action,
    required this.prdId,
    required this.builder,
  });

  final HistoryAction action;
  final String prdId;
  final Widget Function(bool allowed, Prd? prd) builder;

  @override
  Widget build(BuildContext context) {
    final me = context.select<Session, String?>((s) => s.user?.id);
    return _HistoryAccess(
      key: ValueKey((me, prdId, action)),
      action: action,
      prdId: prdId,
      me: me,
      builder: builder,
    );
  }
}

class _HistoryAccess extends StatefulWidget {
  const _HistoryAccess({
    super.key,
    required this.action,
    required this.prdId,
    required this.me,
    required this.builder,
  });

  final HistoryAction action;
  final String prdId;
  final String? me;
  final Widget Function(bool allowed, Prd? prd) builder;

  @override
  State<_HistoryAccess> createState() => _HistoryAccessState();
}

class _HistoryAccessState extends State<_HistoryAccess> {
  Prd? prd;
  bool allowed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = context.read<Session>();
    final focus = context.read<LoopFocus>();
    try {
      final loaded = await session.api.getPrd(widget.prdId);
      if (!mounted) return;
      rememberPrdPlace(focus, loaded);
      setState(() => prd = loaded);
      final may = await widget.action._check(session, loaded, widget.me);
      if (mounted) setState(() => allowed = may);
    } catch (_) {
      // The history says itself what went wrong; without the PRD it is read-only.
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(allowed, prd);
}
