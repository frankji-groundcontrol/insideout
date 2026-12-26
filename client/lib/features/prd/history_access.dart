import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/session.dart';

/// Page management alone grants neither of the history writes. The server
/// checks workspace membership and the corresponding rule again on every POST.
enum HistoryAction {
  snapshot,
  commit;

  bool allowed(String userId, Prd prd, {String? role}) =>
      prd.authorId == userId || (this == commit && role == 'admin');

  Future<bool> _check(Session session, String prdId, String? userId) async {
    if (userId == null) return false;
    final prd = await session.api.getPrd(prdId);
    if (allowed(userId, prd)) return true;
    if (this == snapshot || prd.access != 'manage') return false;
    final workspace = await session.api.getWorkspace(prd.workspaceId);
    return allowed(userId, prd, role: workspace.myRole);
  }
}

/// Load permissions alongside the history. A slow or failed role lookup must
/// not prevent a reader from inspecting the versions they can already see.
class HistoryAccess extends StatelessWidget {
  const HistoryAccess({
    super.key,
    required this.action,
    required this.prdId,
    required this.builder,
  });

  final HistoryAction action;
  final String prdId;
  final Widget Function(bool allowed) builder;

  @override
  Widget build(BuildContext context) {
    final me = context.select<Session, String?>((s) => s.user?.id);
    return FutureProvider<bool>(
      key: ValueKey((me, prdId, action)),
      create: (context) => action._check(context.read<Session>(), prdId, me),
      initialData: false,
      catchError: (_, _) => false,
      child: Builder(builder: (context) => builder(context.watch<bool>())),
    );
  }
}
