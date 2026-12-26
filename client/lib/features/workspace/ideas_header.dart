import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/cobalt.dart';

/// Top header for the Ideas wall: clickable `Dashboard / <Workspace> / Ideas`
/// breadcrumb so users are never stranded inside a workspace, followed by a
/// left-aligned title and one-line explanation of how ideas become PRDs.
class IdeasHeader extends StatelessWidget {
  const IdeasHeader({
    super.key,
    required this.workspaceId,
    required this.workspaceTitle,
  });

  final String workspaceId;
  final String? workspaceTitle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final wsLabel = (workspaceTitle?.trim().isNotEmpty ?? false)
        ? workspaceTitle!.trim()
        : l10n.t('workspace.title');
    final crumbStyle = theme.textTheme.labelMedium?.copyWith(
      color: palette.fgSecondary,
    );
    final linkStyle = crumbStyle?.copyWith(
      color: palette.brand,
      decoration: TextDecoration.underline,
      decorationColor: palette.brand.withValues(alpha: 0.5),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Cobalt.space2,
          runSpacing: Cobalt.space1,
          children: [
            _CrumbLink(
              label: l10n.t('nav.dashboard'),
              style: linkStyle,
              onTap: () => context.go('/dashboard'),
            ),
            Text('/', style: crumbStyle),
            _CrumbLink(
              label: wsLabel,
              style: linkStyle,
              onTap: () => context.go('/workspace/$workspaceId'),
            ),
            Text('/', style: crumbStyle),
            Text(
              l10n.t('idea.wallTitle'),
              style: crumbStyle?.copyWith(color: palette.fgPrimary),
            ),
          ],
        ),
        const SizedBox(height: Cobalt.space4),
        Text(
          l10n.t('idea.wallTitle'),
          style: theme.textTheme.headlineLarge?.copyWith(
            color: palette.fgPrimary,
          ),
        ),
        const SizedBox(height: Cobalt.space2),
        Text(
          l10n.t('idea.wallLead'),
          style: theme.textTheme.bodyLarge?.copyWith(
            color: palette.fgSecondary,
          ),
        ),
      ],
    );
  }
}

class _CrumbLink extends StatelessWidget {
  const _CrumbLink({required this.label, required this.style, required this.onTap});

  final String label;
  final TextStyle? style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(label, style: style),
      ),
    ),
  );
}
