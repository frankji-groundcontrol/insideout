import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_field.dart';
import '../../theme/block_icon_button.dart';
import '../../theme/cobalt.dart';

/// One person on a page: their level, why they have it, and, for a level given
/// on this page, the fields that change it or take it back.
class PageAccessPerson extends StatelessWidget {
  const PageAccessPerson({
    super.key,
    required this.person,
    required this.pageId,
    required this.hasBelow,
    required this.onGrant,
    required this.onRemove,
  });

  final PagePerson person;
  final String pageId;
  final bool hasBelow;
  final ValueChanged<PageGrant> onGrant;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    final grant = person.grant;
    final reason = person.reason == 'grant' && person.sourceId != pageId
        ? 'from'
        : person.reason;
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(person.name, style: theme.textTheme.titleSmall),
                    Text(
                      '${t('access.level.${person.level}')} · '
                      '${t('access.reason.$reason', {'title': person.sourceTitle})}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (grant != null)
                BlockIconButton(
                  icon: Icons.close,
                  tooltip: t('access.remove', {'name': person.name}),
                  onPressed: onRemove,
                ),
            ],
          ),
          if (grant != null) ...[
            const SizedBox(height: Cobalt.space1),
            PageGrantFields(
              grant: grant,
              hasBelow: hasBelow,
              name: person.name,
              onChanged: onGrant,
            ),
          ],
        ],
      ),
    );
  }
}

/// The level, and whether it reaches the pages below. [name] says whose, for
/// a screen reader.
class PageGrantFields extends StatelessWidget {
  const PageGrantFields({
    super.key,
    required this.grant,
    required this.hasBelow,
    required this.onChanged,
    this.name,
  });

  final PageGrant grant;

  /// A PRD has no pages below it.
  final bool hasBelow;
  final ValueChanged<PageGrant> onChanged;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    Widget named(String key, Widget child) => name == null
        ? child
        : Semantics(
            label: t(key, {'name': name}),
            container: true,
            child: child,
          );
    final level = named(
      'access.levelOf',
      BlockSelect<String>(
        dense: true,
        value: grant.level,
        options: [
          for (final level in const ['view', 'edit', 'manage'])
            (value: level, label: t('access.level.$level')),
        ],
        onChanged: (v) => v == null || v == grant.level
            ? null
            : onChanged((level: v, below: grant.below)),
      ),
    );
    if (!hasBelow) return level;
    final scope = named(
      'access.scopeOf',
      BlockSelect<bool>(
        dense: true,
        value: grant.below,
        options: [
          (value: true, label: t('access.scope.below')),
          (value: false, label: t('access.scope.only')),
        ],
        onChanged: (v) => v == null || v == grant.below
            ? null
            : onChanged((level: grant.level, below: v)),
      ),
    );
    // Side by side on a phone, both choices are cut to the same words.
    return MediaQuery.sizeOf(context).width < Cobalt.bpNarrow
        ? Column(spacing: Cobalt.space2, children: [level, scope])
        : Row(
            spacing: Cobalt.space2,
            children: [
              Expanded(child: level),
              Expanded(child: scope),
            ],
          );
  }
}

/// The lock beside the title of a page only named people open.
class RestrictedMark extends StatelessWidget {
  const RestrictedMark({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.watch<Appearance>().t('access.badge'),
    child: Icon(
      Icons.lock_outline,
      size: size,
      color: Cobalt.of(context).fgMuted,
    ),
  );
}
