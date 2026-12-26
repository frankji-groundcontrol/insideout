import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';

/// Around every page: stands in for one that needs a login while the server
/// cannot be reached to check it, and hides one, keeping what was typed, after
/// a sign-out in another tab.
class SessionGate extends StatelessWidget {
  const SessionGate({super.key, required this.public, required this.child});

  /// Whether [child] opens without a login.
  final bool public;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final (away, hidden) = context.select(
      (Session s) => (s.unreachable, s.endedElsewhere),
    );
    if (away != null && !public) return ServerAwayPage(error: away);
    return Visibility(visible: !hidden, maintainState: true, child: child);
  }
}

/// The stored login could not be checked; it stays, and so does the address.
class ServerAwayPage extends StatefulWidget {
  const ServerAwayPage({super.key, required this.error});

  final Object error;

  @override
  State<ServerAwayPage> createState() => _ServerAwayPageState();
}

class _ServerAwayPageState extends State<ServerAwayPage> {
  bool _trying = false;

  Future<void> _retry() async {
    setState(() => _trying = true);
    await context.read<Session>().hydrate();
    if (mounted) setState(() => _trying = false);
  }

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: _trying
        ? const BlockLoading()
        : BlockError(error: widget.error, onRetry: _retry),
  );
}

/// An address no page has.
class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return AppScaffold(
      body: BlockEmpty(
        icon: Icons.link_off,
        title: t('error.pageMissing'),
        body: t('error.pageMissingHint'),
        action: BlockButton(
          label: t('nav.dashboard'),
          onPressed: () => context.go('/dashboard'),
        ),
      ),
    );
  }
}
