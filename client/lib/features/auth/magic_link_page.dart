import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../session/appearance.dart';
import '../../session/emailed_page.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import 'auth_door.dart';
import 'auth_form_errors.dart';

/// `/magic-link?token=...`: the landing page for the emailed sign-in link.
/// Consumes the one-time token on load — success lands on the page this browser
/// asked the link for ([takeEmailedPage]), a refusal shows the dead-link state,
/// and anything else, where the link may still be good, offers another try.
class MagicLinkPage extends StatefulWidget {
  const MagicLinkPage({super.key, required this.token});

  final String token;

  @override
  State<MagicLinkPage> createState() => _MagicLinkPageState();
}

class _MagicLinkPageState extends State<MagicLinkPage> {
  /// Why it did not work; null while it is tried.
  Object? _failure;
  late final String _token;

  @override
  void initState() {
    super.initState();
    _token = widget.token;
    WidgetsBinding.instance.addPostFrameCallback((_) => _consume());
  }

  Future<void> _consume() async {
    if (_failure != null) setState(() => _failure = null);
    try {
      await context.read<Session>().consumeMagicLink(_token);
      final page = await takeEmailedPage();
      if (mounted) context.go(page);
    } catch (e) {
      if (mounted) setState(() => _failure = e);
    }
  }

  bool get _refused => switch (_failure) {
    ApiException(status: 400 || 401) => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return Scaffold(
      body: AuthDoor(
        greeting: l10n.t('magic.title'),
        onClose: () => context.go('/'),
        child: _failure == null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const BlockLoader(size: Cobalt.space6),
                  const SizedBox(height: Cobalt.space4),
                  Text(
                    l10n.t('magic.working'),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BlockBanner(
                    message: signInError(
                      _failure!,
                      l10n.t,
                      refused: 'magic.error',
                    ),
                  ),
                  const SizedBox(height: Cobalt.space6),
                  if (!_refused) ...[
                    BlockButton(
                      label: l10n.t('common.retry'),
                      expand: true,
                      onPressed: _consume,
                    ),
                    const SizedBox(height: Cobalt.space1),
                  ],
                  BlockButton(
                    label: l10n.t('magic.back'),
                    variant: _refused
                        ? BlockButtonVariant.primary
                        : BlockButtonVariant.ghost,
                    expand: true,
                    onPressed: () => context.go('/login'),
                  ),
                ],
              ),
      ),
    );
  }
}
