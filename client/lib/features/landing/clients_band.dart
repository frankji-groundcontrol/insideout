import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../theme/field_card.dart';
import '../../theme/ink_motion.dart';

/// Client entry points band: explains how users arrive on mobile/tablet,
/// desktop web, or CLI/MCP coding agents over the same `/api/v1` contract.
class ClientsBand extends StatelessWidget {
  const ClientsBand({super.key});

  static const _cards = [
    (
      icon: Icons.smartphone_outlined,
      titleKey: 'landing.clientMobileTitle',
      bodyKey: 'landing.clientMobileBody',
    ),
    (
      icon: Icons.desktop_windows_outlined,
      titleKey: 'landing.clientDesktopTitle',
      bodyKey: 'landing.clientDesktopBody',
    ),
    (
      icon: Icons.terminal_outlined,
      titleKey: 'landing.clientAgentTitle',
      bodyKey: 'landing.clientAgentBody',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= Cobalt.bpWide;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space6,
        vertical: Cobalt.space8,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
          child: InkReveal(
            whenVisible: true,
            duration: const Duration(milliseconds: 600),
            dy: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('landing.clientsEyebrow').toUpperCase(),
                  style: eyebrow(context),
                ),
                const SizedBox(height: Cobalt.space2),
                Text(
                  l10n.t('landing.clientsTitle'),
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: Cobalt.space6),
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < _cards.length; i++) ...[
                        if (i > 0) const SizedBox(width: Cobalt.space4),
                        Expanded(
                          child: _ClientCard(
                            icon: _cards[i].icon,
                            title: l10n.t(_cards[i].titleKey),
                            body: l10n.t(_cards[i].bodyKey),
                          ),
                        ),
                      ],
                    ],
                  )
                else
                  Column(
                    children: [
                      for (var i = 0; i < _cards.length; i++) ...[
                        if (i > 0) const SizedBox(height: Cobalt.space3),
                        _ClientCard(
                          icon: _cards[i].icon,
                          title: l10n.t(_cards[i].titleKey),
                          body: l10n.t(_cards[i].bodyKey),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    return FieldCard(
      padding: const EdgeInsets.all(Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: palette.brand),
          const SizedBox(height: Cobalt.space3),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: Cobalt.space2),
          Text(body, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
