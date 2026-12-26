import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import 'auth_divider.dart';
import 'mail_off_notice.dart';

/// Alternate sign-in buttons and footer links beneath the password form.
class AuthLoginAlternatives extends StatelessWidget {
  const AuthLoginAlternatives({
    super.key,
    required this.mailOff,
    required this.onMagic,
    required this.onCode,
    this.onSwitch,
  });

  final bool mailOff;
  final VoidCallback onMagic;
  final VoidCallback onCode;
  final VoidCallback? onSwitch;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Cobalt.space6),
        if (mailOff) ...[
          const MailOffNotice(),
          const SizedBox(height: Cobalt.space3),
        ],
        OtherWaysDivider(label: l10n.t('login.otherWays')),
        const SizedBox(height: Cobalt.space3),
        Row(
          children: [
            Expanded(
              child: BlockButton(
                label: l10n.t('login.magicLinkShort'),
                variant: BlockButtonVariant.secondary,
                expand: true,
                onPressed: onMagic,
              ),
            ),
            const SizedBox(width: Cobalt.space3),
            Expanded(
              child: BlockButton(
                label: l10n.t('login.codeLinkShort'),
                variant: BlockButtonVariant.secondary,
                expand: true,
                onPressed: onCode,
              ),
            ),
          ],
        ),
        const SizedBox(height: Cobalt.space1),
        Row(
          children: [
            Expanded(
              child: BlockButton(
                label: l10n.t('login.forgot'),
                variant: BlockButtonVariant.ghost,
                size: BlockButtonSize.sm,
                expand: true,
                onPressed: () => context.go('/forgot-password'),
              ),
            ),
            Expanded(
              child: BlockButton(
                label: l10n.t('login.noAccount'),
                variant: BlockButtonVariant.ghost,
                size: BlockButtonSize.sm,
                expand: true,
                onPressed: onSwitch,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A quiet full-width button beneath the form.
class AuthFormLink extends StatelessWidget {
  const AuthFormLink(this.labelKey, {super.key, required this.onPressed});

  final String labelKey;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => BlockButton(
    label: context.watch<Appearance>().t(labelKey),
    variant: BlockButtonVariant.ghost,
    expand: true,
    onPressed: onPressed,
  );
}
