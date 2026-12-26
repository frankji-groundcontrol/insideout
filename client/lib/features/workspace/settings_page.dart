import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../widgets/guarded_action.dart';
import 'member_card.dart';
import 'time_zone_card.dart';
import 'workspace_invite_card.dart';
import 'workspace_questions.dart';

/// A settings form reads as a document, not a dashboard — the column stays
/// narrower than the content cap.
const double _formColumnWidth = 640;

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Future<({Workspace ws, List<WorkspaceMember> members})> _future;
  final title = TextEditingController();
  final description = TextEditingController();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    super.dispose();
  }

  // What _load last seeded each field with: a reload (say, after a member
  // action) keeps whatever the member typed over the seed, while untouched
  // fields still adopt the server's newer value.
  String? _seededTitle;
  String? _seededDescription;

  Future<({Workspace ws, List<WorkspaceMember> members})> _load() async {
    final api = context.read<Session>().api;
    final ws = await api.getWorkspace(widget.workspaceId);
    if (!mounted) {
      // The page left while the fetch was out; its controllers are disposed
      // and nothing can show the answer.
      return (ws: ws, members: const <WorkspaceMember>[]);
    }
    if (_seededTitle == null || title.text == _seededTitle) {
      _seededTitle = ws.title;
      title.text = ws.title;
    }
    if (_seededDescription == null || description.text == _seededDescription) {
      _seededDescription = ws.description;
      description.text = ws.description;
    }
    return (ws: ws, members: await api.listMembers(widget.workspaceId));
  }

  Future<void> _reload() async {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _save() async {
    final done = await guardWrite(
      context,
      () => context.read<Session>().api.updateWorkspace(
        widget.workspaceId,
        title: title.text.trim(),
        description: description.text,
      ),
    );
    if (done && mounted) await _reload();
  }

  void _goHome() {
    context.read<LoopFocus>().forgetWorkspace(widget.workspaceId);
    context.go('/dashboard');
  }

  Future<void> _delete(Workspace ws) async {
    if (!await askDeletion(context, ws) || !mounted) return;
    final done = await guardWrite(
      context,
      () => context.read<Session>().api.deleteWorkspace(widget.workspaceId),
    );
    if (done && mounted) _goHome();
  }

  Future<void> _memberAction(
    Workspace ws,
    WorkspaceMember m,
    String value,
  ) async {
    final api = context.read<Session>().api;
    final leaving = value == 'remove' && _self(m);
    final ok = await switch (value) {
      'owner' => _confirmHandOver(m),
      'remove' => askRemoval(context, ws, m, leaving: leaving),
      _ => Future.value(true),
    };
    if (!ok || !mounted) return;
    final done = await guardWrite(
      context,
      () => switch (value) {
        'remove' => api.removeMember(widget.workspaceId, m.userId),
        'owner' => api.transferWorkspace(widget.workspaceId, m.userId),
        _ => api.updateMemberRole(widget.workspaceId, m.userId, value),
      },
    );
    if (!done || !mounted) return;
    // Someone who left can no longer read this page.
    if (leaving) return _goHome();
    await _reload();
  }

  Future<void> _newCode() async {
    final t = context.read<Appearance>().t;
    final ok = await showBlockConfirm(
      context: context,
      title: t('workspace.newCodeTitle'),
      message: t('workspace.newCodeConfirm'),
      confirmText: t('workspace.newCode'),
    );
    if (!ok || !mounted) return;
    final done = await guardWrite(
      context,
      () => context.read<Session>().api.renewWorkspaceCode(widget.workspaceId),
    );
    if (done && mounted) await _reload();
  }

  Future<bool> _confirmHandOver(WorkspaceMember m) {
    final t = context.read<Appearance>().t;
    return showBlockConfirm(
      context: context,
      title: t('workspace.handOver'),
      message: t('workspace.handOverConfirm', {'name': m.username}),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<({Workspace ws, List<WorkspaceMember> members})>(
      future: _future,
      builder: (context, snap) {
        final l10n = context.watch<Appearance>();
        return AppScaffold(
          title: l10n.t('workspace.settingsTitle'),
          paintTitle: true,
          titleInset: Cobalt.space4,
          titleWidth: _formColumnWidth,
          body: !snap.hasData
              ? readGate(snap, _reload)
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: _formColumnWidth,
                    ),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        Cobalt.space4,
                        Cobalt.space4,
                        Cobalt.space4,
                        ProductDock.clearance,
                      ),
                      children: [
                        ..._about(context, snap.data!.ws),
                        const SizedBox(height: Cobalt.space8),
                        TimeZoneCard(
                          workspace: snap.data!.ws,
                          onChanged: _reload,
                        ),
                        const SizedBox(height: Cobalt.space3),
                        WorkspaceInviteCard(
                          workspace: snap.data!.ws,
                          members: snap.data!.members,
                          showAccountHint: false,
                          onNewCode: _newCode,
                        ),
                        const SizedBox(height: Cobalt.space8),
                        Text(
                          l10n.t('workspace.membersTitle').toUpperCase(),
                          style: eyebrow(context),
                        ),
                        const SizedBox(height: Cobalt.space3),
                        for (final m in snap.data!.members) ...[
                          MemberCard(
                            member: m,
                            workspace: snap.data!.ws,
                            self: _self(m),
                            onAction: (value) =>
                                _memberAction(snap.data!.ws, m, value),
                          ),
                          const SizedBox(height: Cobalt.space3),
                        ],
                        const SizedBox(height: Cobalt.space4),
                        if (snap.data!.ws.canDelete)
                          BlockButton(
                            label: l10n.t('workspace.deleteWorkspace'),
                            icon: Icons.delete_outline,
                            variant: BlockButtonVariant.danger,
                            expand: true,
                            onPressed: () => _delete(snap.data!.ws),
                          ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  /// The title and description: fields and Save for whoever the server lets
  /// edit, read-only text for anyone else (rv5-FE-05).
  List<Widget> _about(BuildContext context, Workspace ws) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    if (!ws.canEdit) {
      return [
        Text(ws.title, style: theme.textTheme.titleLarge),
        if (ws.description.isNotEmpty) ...[
          const SizedBox(height: Cobalt.space2),
          Text(ws.description, style: theme.textTheme.bodyMedium),
        ],
      ];
    }
    return [
      BlockField(
        label: l10n.t('workspace.createNamePlaceholder'),
        controller: title,
      ),
      const SizedBox(height: Cobalt.space3),
      BlockTextarea(
        label: l10n.t('workspace.createDescPlaceholder'),
        controller: description,
      ),
      const SizedBox(height: Cobalt.space4),
      BlockButton(
        label: l10n.t('common.save'),
        icon: Icons.save_outlined,
        expand: true,
        onPressed: _save,
      ),
    ];
  }

  bool _self(WorkspaceMember m) => m.userId == context.read<Session>().user?.id;
}
