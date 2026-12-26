import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import 'page_access_person.dart';

/// Who can open one page, for someone who manages it: whether it follows the
/// page above, who is named on it, and a line to add someone. Each change is
/// saved as it is made. Resolves when the dialog closes; the page behind it
/// then reads itself again.
Future<void> showPageAccess(
  BuildContext context, {
  required PageKind kind,
  required String id,
  required String title,
  required String workspaceId,

  /// Whether a page sits above it; else it follows the workspace.
  required bool hasParent,
}) => showBlockModal<void>(
  context: context,
  title: context.read<Appearance>().t('access.of', {'title': title}),
  body: _PageAccessBody(
    kind: kind,
    id: id,
    workspaceId: workspaceId,
    hasParent: hasParent,
  ),
);

class _PageAccessBody extends StatefulWidget {
  const _PageAccessBody({
    required this.kind,
    required this.id,
    required this.workspaceId,
    required this.hasParent,
  });

  final PageKind kind;
  final String id;
  final String workspaceId;
  final bool hasParent;

  @override
  State<_PageAccessBody> createState() => _PageAccessBodyState();
}

class _PageAccessBodyState extends State<_PageAccessBody> {
  late Future<(PageAccess, List<WorkspaceMember>)> _future = _load();
  var _busy = false;
  Object? _error;
  String? _adding;
  PageGrant _newGrant = (level: 'view', below: true);

  Future<(PageAccess, List<WorkspaceMember>)> _load() {
    final api = context.read<Session>().api;
    return (
      api.pageAccess(widget.kind, widget.id),
      api.listMembers(widget.workspaceId),
    ).wait;
  }

  void _retry() => setState(() => _future = _load());

  Future<void> _change(Future<void> Function() write) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await write();
      final fresh = _load();
      // The list stays up until the new one is in.
      await fresh;
      if (!mounted) return;
      setState(() => _future = fresh);
    } catch (e) {
      // Shown here: a snack bar would sit behind the dialog.
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(String userId, PageGrant grant) => _change(() async {
    await context.read<Session>().api.sharePage(
      widget.kind,
      widget.id,
      userId,
      grant,
    );
    _adding = null;
  });

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _future,
    builder: (context, snap) {
      if (!snap.hasData) return readGate(snap, _retry);
      final (access, members) = snap.data!;
      final t = context.watch<Appearance>().t;
      final theme = Theme.of(context);
      final api = context.read<Session>().api;
      return AbsorbPointer(
        absorbing: _busy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._rule(access, t, theme),
            const SizedBox(height: Cobalt.space4),
            for (final p in access.people)
              PageAccessPerson(
                person: p,
                pageId: widget.id,
                hasBelow: widget.kind != PageKind.prd,
                onGrant: (g) => _share(p.userId, g),
                onRemove: () => _change(
                  () => api.unsharePage(widget.kind, widget.id, p.userId),
                ),
              ),
            const SizedBox(height: Cobalt.space4),
            ..._add(access, members, t, theme),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: Cobalt.space3),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    localizedError(_error!, t),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );

  /// The page's rule in one sentence, and the button that changes it.
  List<Widget> _rule(PageAccess access, TFn t, ThemeData theme) => [
    Text(
      t(
        access.restricted
            ? 'access.restricted'
            : access.open
            ? 'access.open'
            : 'access.inherited',
      ),
      style: theme.textTheme.bodyLarge,
    ),
    const SizedBox(height: Cobalt.space3),
    Align(
      alignment: Alignment.centerLeft,
      child: BlockButton(
        label: t(
          !access.restricted
              ? 'access.restrict'
              : widget.hasParent
              ? 'access.unrestrict'
              : 'access.unrestrictProject',
        ),
        icon: access.restricted ? Icons.lock_open_outlined : Icons.lock_outline,
        size: BlockButtonSize.sm,
        variant: BlockButtonVariant.secondary,
        onPressed: () => _change(
          () => context.read<Session>().api.restrictPage(
            widget.kind,
            widget.id,
            !access.restricted,
          ),
        ),
      ),
    ),
    if (!access.restricted)
      Padding(
        padding: const EdgeInsets.only(top: Cobalt.space1),
        child: Text(
          t(
            widget.hasParent
                ? 'access.restrictHint'
                : 'access.restrictHintProject',
          ),
          style: theme.textTheme.bodySmall,
        ),
      ),
  ];

  /// Members this page has given nothing to yet; whoever always manages it
  /// needs nothing.
  List<Widget> _add(
    PageAccess access,
    List<WorkspaceMember> members,
    TFn t,
    ThemeData theme,
  ) {
    final settled = {
      for (final p in access.people)
        if (p.grant != null || p.reason != 'grant') p.userId,
    };
    return [
      Text(t('access.add'), style: theme.textTheme.titleSmall),
      const SizedBox(height: Cobalt.space2),
      BlockSelect<String?>(
        key: const Key('access-person'),
        value: _adding,
        placeholder: t('access.addPick'),
        options: [
          for (final m in members)
            if (!settled.contains(m.userId))
              (value: m.userId, label: m.username),
        ],
        onChanged: (v) => setState(() => _adding = v),
      ),
      const SizedBox(height: Cobalt.space2),
      PageGrantFields(
        grant: _newGrant,
        hasBelow: widget.kind != PageKind.prd,
        onChanged: (g) => setState(() => _newGrant = g),
      ),
      const SizedBox(height: Cobalt.space3),
      Align(
        alignment: Alignment.centerLeft,
        child: BlockButton(
          label: t('access.addAction'),
          icon: Icons.person_add_alt,
          onPressed: _adding == null || _busy
              ? null
              : () => _share(_adding!, _newGrant),
        ),
      ),
    ];
  }
}
