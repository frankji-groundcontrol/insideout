import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/errors.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../chrome/product_dock.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import '../access/ask_access.dart';
import '../access/page_access_dialog.dart';
import '../access/still_open.dart';
import 'project_dialogs.dart';
import 'project_github_card.dart';
import 'project_header.dart';
import 'project_leaf_evidence.dart';
import 'project_updates_feed.dart';
import 'withheld_project.dart';

/// Clears the top-right utility block on the field; the body extends behind
/// the dock (AppScaffold extendBody).
const double _topInset = 64;

class ProjectPage extends StatefulWidget {
  const ProjectPage({super.key, required this.id});

  final String id;

  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends State<ProjectPage>
    with FollowsAlerts<ProjectPage>, StillOpen<ProjectPage> {
  late Future<ProjectDetail> _future;
  final repo = TextEditingController();
  final _scroll = ScrollController();
  Timer? _flashTimer;
  var _flash = false;
  var _lastPulse = 0;
  late final LoopFocus _focus;

  /// The workspace members: the owner's name and the edit dialog's picker.
  List<WorkspaceMember> _members = const [];

  /// Only an admin hands a project over (the server refuses anyone else).
  bool get _isAdmin {
    final me = context.read<Session>().user?.id;
    return _members.any((m) => m.userId == me && m.role == 'admin');
  }

  /// The server's rule: an update is its author's, or an admin's.
  bool _mayChange(ProjectUpdate u) =>
      _isAdmin || u.authorId == context.read<Session>().user?.id;

  @override
  void initState() {
    super.initState();
    _focus = context.read<LoopFocus>();
    _focus.rememberProject(widget.id);
    // The dock bumps evidencePulse when its Evidence step is tapped while
    // this page is already the destination; one-shot per bump (the counter
    // also filters the focus's other notifications).
    _lastPulse = _focus.evidencePulse;
    _focus.addListener(_onEvidencePulse);
    _future = _load();
  }

  @override
  void dispose() {
    // Already deactivated: context.read would throw and skip the timer cancel.
    _flashTimer?.cancel();
    _focus.removeListener(_onEvidencePulse);
    _scroll.dispose();
    repo.dispose();
    super.dispose();
  }

  /// Pulse from the dock's Evidence item: scroll the evidence header back
  /// into view and flash it, so the tap reads as "you are here".
  void _onEvidencePulse() {
    if (_focus.evidencePulse == _lastPulse) return;
    _lastPulse = _focus.evidencePulse;
    if (!mounted) return;
    setState(() => _flash = true);
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => _flash = false);
    });
    if (_scroll.hasClients) {
      // A ticker animation does not move on the pump that shows the flash.
      _scroll.jumpTo(0);
    }
  }

  Future<ProjectDetail> _load() async {
    final api = context.read<Session>().api;
    final data = await api.getProject(widget.id);
    if (!mounted) return data;
    final ws = data.project.workspaceId;
    _focus.rememberProject(widget.id, workspaceId: ws);
    isOpen = data.project.access != 'none';
    if (!isOpen) return data;
    repo.text = data.project.repoUrl;
    // The page still works without names; the owner line just stays empty.
    final members = await api.listMembers(ws).catchError((_) => _members);
    if (mounted) _members = members;
    return data;
  }

  /// The bell changed, which it does when a project is taken away: read then
  /// whether this one still opens. What is on screen stays while it does.
  @override
  Future<void> onAlerts() => askStillOpen();

  @override
  bool isOpen = false;

  @override
  Future<bool> stillOpen(ApiClient api) async =>
      (await api.getProject(widget.id)).project.access != 'none';

  /// Read again, for what the closed page says.
  @override
  void onClosed(ApiException? error) {
    isOpen = false;
    _reload();
  }

  Future<T> _writing<T>(Future<T> write) =>
      write.onError<ApiException>((e, stack) {
        // "Not found" on a page that is open: it was closed, or is gone.
        if (e.status == 404 && mounted) onClosed(e);
        Error.throwWithStackTrace(e, stack);
      });

  Future<void> _reload() async {
    setState(() {
      // It may fail before the page listens to it.
      _future = _load()..ignore();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        final l10n = context.watch<Appearance>();
        final project = snap.data?.project;
        final title = project?.title ?? l10n.t('evidence.title');
        return AppScaffold(
          body: !snap.hasData
              ? pageGate(snap, _reload, kind: PageKind.project, id: widget.id)
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: Cobalt.contentMaxWidth,
                    ),
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(
                        28,
                        _topInset,
                        28,
                        ProductDock.clearance,
                      ),
                      children: [
                        ProjectHeader(
                          title: title,
                          description: project!.description,
                          ownerName: project.access == 'none'
                              ? '' // withheld, like the rest
                              : projectOwnerName(project.ownerId, _members),
                          flash: _flash,
                          restricted: project.restricted,
                        ),
                        const SizedBox(height: 20),
                        if (project.access == 'none')
                          WithheldProject(projectId: widget.id)
                        else ...[
                          _buttons(project),
                          if (project.canWritePlan) ...[
                            const SizedBox(height: 20),
                            ProjectGithubCard(
                              projectId: widget.id,
                              repo: repo,
                              onChanged: _reload,
                            ),
                          ],
                          ProjectLeafEvidence(
                            key: ObjectKey(project),
                            projectId: widget.id,
                          ),
                          const SizedBox(height: 20),
                          ProjectUpdatesFeed(
                            projectId: widget.id,
                            updates: snap.data!.updates,
                            nextCursor: snap.data!.nextCursor,
                            canDecide: project.canWritePlan,
                            onAdd: _addUpdate,
                            mayChange: _mayChange,
                            onChanged: _reload,
                            onEdit: (u, content) => _writing(
                              context.read<Session>().api.editUpdate(
                                u.id,
                                content,
                              ),
                            ),
                            onRemove: (u) => _writing(
                              context.read<Session>().api.removeUpdate(u.id),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _buttons(Project project) {
    final l10n = context.watch<Appearance>();
    return Wrap(
      spacing: Cobalt.space2,
      runSpacing: Cobalt.space2,
      children: [
        BlockButton(
          label: l10n.t('roadmap.title'),
          icon: Icons.account_tree_outlined,
          onPressed: () => context.go('/projects/${widget.id}/roadmap'),
        ),
        if (project.prdId case final String prdId)
          BlockButton(
            label: l10n.t('project.openPrd'),
            icon: Icons.description_outlined,
            variant: BlockButtonVariant.secondary,
            onPressed: () {
              _focus.rememberPrd(prdId);
              context.go('/prd/$prdId');
            },
          ),
        if (project.canEdit)
          BlockButton(
            label: l10n.t('project.edit'),
            icon: Icons.edit_outlined,
            variant: BlockButtonVariant.secondary,
            onPressed: () => _edit(project),
          ),
        if (project.access == 'manage')
          BlockButton(
            label: l10n.t('access.title'),
            icon: Icons.group_outlined,
            variant: BlockButtonVariant.secondary,
            onPressed: () => _access(project),
          ),
        // Deleting a project is an admin's alone.
        if (_isAdmin)
          BlockButton(
            label: l10n.t('project.delete'),
            icon: Icons.delete_outline,
            variant: BlockButtonVariant.danger,
            onPressed: () => _delete(project),
          ),
      ],
    );
  }

  Future<void> _edit(Project data) async {
    final api = context.read<Session>().api;
    final done = await showProjectEdit(
      context,
      data,
      members: _isAdmin ? _members : null,
      save: (edits) => _writing(
        api.updateProject(
          widget.id,
          title: edits.title,
          description: edits.description,
          status: edits.status,
          // Sent only when changed (PARB-08); '' hands the project to no one.
          ownerId: edits.ownerId == (data.ownerId ?? '') ? null : edits.ownerId,
        ),
      ),
    );
    if (done && mounted) await _reload();
  }

  Future<void> _access(Project data) async {
    await showPageAccess(
      context,
      kind: PageKind.project,
      id: data.id,
      title: data.title,
      workspaceId: data.workspaceId,
      hasParent: false,
    );
    if (mounted) await _reload();
  }

  Future<void> _delete(Project data) async {
    final api = context.read<Session>().api;
    int? tasks;
    try {
      tasks = (await api.listRoadmap(widget.id)).length;
    } on Exception {
      // Asked without the number.
    }
    if (!mounted) return;
    if (!await showProjectDelete(context, data.title, tasks) || !mounted) {
      return;
    }
    final wsId = data.workspaceId;
    final done = await guardWrite(
      context,
      () => api.deleteProject(widget.id),
      failedKey: 'write.notDeleted',
    );
    if (done && mounted) context.go('/workspace/$wsId');
  }

  Future<void> _addUpdate() async {
    final api = context.read<Session>().api;
    final done = await showProjectAddUpdate(
      context,
      post: (kind, content) =>
          _writing(api.addUpdate(widget.id, kind, content)),
    );
    if (done && mounted) await _reload();
  }
}
