import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_form.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../widgets/guarded_action.dart';
import '../access/ask_access.dart';
import 'plan_coach.dart';
import 'roadmap_bands.dart';
import 'roadmap_breadcrumb.dart';
import 'roadmap_canvas.dart';
import 'roadmap_controller.dart';
import 'roadmap_glance_lines.dart';
import 'roadmap_header.dart';
import 'roadmap_lens_banner.dart';
import 'roadmap_node_card.dart';
import 'roadmap_node_detail.dart';
import 'roadmap_progress_view.dart';
import 'roadmap_step_add.dart';
import 'roadmap_step_flow.dart';
import 'roadmap_tree.dart';
import 'roadmap_window_layer.dart';
import 'roadmap_prd_link.dart';

part 'roadmap_page_task.dart';
part 'roadmap_page_views.dart';

class RoadmapPage extends StatefulWidget {
  const RoadmapPage({
    super.key,
    required this.projectId,
    this.rootId,
    this.view,
    this.ask,
    this.embedded = false,
    this.onReroot,
    this.onNode,
    this.onDeleted,
  });

  final String projectId;

  /// The node opened as its own tree (/projects/:id/roadmap/:nodeId): the
  /// page shows it and the nodes below it. Null for the whole project.
  final String? rootId;

  /// The view to open on (`?view=canvas`), and where a picked one is kept.
  /// When absent or unknown: Progress, or on the way back to a project's
  /// roadmap the view it was left in.
  final String? view;

  /// Opens the coach and asks it something: `commit` (`?ask=commit`), what the
  /// plan needs now that the PRD has changed.
  final String? ask;

  /// Inside a node's window or phone sheet: no app chrome or dock, the view
  /// toggles in the header, and nodes open on the page's window layer.
  final bool embedded;

  /// A breadcrumb ancestor inside a window: the window re-roots there.
  final void Function(String nodeId)? onReroot;

  /// The opened node as last read, for the window's title bar.
  final void Function(RoadmapNode node)? onNode;

  /// The opened node was deleted in its window.
  final VoidCallback? onDeleted;

  @override
  State<RoadmapPage> createState() => _RoadmapPageState();
}

/// Mine is the canvas over the caller's own branches (owner decision 2: a
/// default view, not a wall); on a node someone else is in charge of it is
/// theirs ("Priya's").
enum _RoadmapView { progress, bands, canvas, mine }

class _RoadmapPageState extends State<RoadmapPage> {
  /// The nodes, progress, presence and cursors; this State keeps the layout
  /// and local UI state only.
  late final RoadmapController _c;
  late _RoadmapView _view;

  /// The view a project's roadmap was last left in, for the way back from an
  /// opened task. Of this run of the app only: [LoopFocus] lives as long.
  static (LoopFocus, String, _RoadmapView)? _left;

  _RoadmapView? get _asked =>
      _RoadmapView.values.where((v) => v.name == widget.view).firstOrNull;

  @override
  void initState() {
    super.initState();
    final focus = context.read<LoopFocus>()..rememberProject(widget.projectId);
    final back = switch (_left) {
      (final f, final project, final view)
          when widget.rootId == null &&
              identical(f, focus) &&
              project == widget.projectId =>
        view,
      _ => _RoadmapView.progress,
    };
    _view = _asked ?? back;
    _leave();
    if (_asked == null && _view != _RoadmapView.progress) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _address());
    }
    _c = RoadmapController(
      context.read<Session>().api,
      projectId: widget.projectId,
      rootId: widget.rootId,
      live: !widget.embedded,
    )..addListener(_changed);
    // The page lets its streams go while its tab is hidden.
    if (!widget.embedded) {
      _lifecycle = AppLifecycleListener(
        onHide: () => _c.setVisible(false),
        onShow: () => _c.setVisible(true),
      );
    }
  }

  AppLifecycleListener? _lifecycle;

  /// A window reloads when the page's stream says the roadmap changed.
  Listenable? _pageChanges;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.embedded || _pageChanges != null) return;
    _pageChanges = RoadmapWindowScope.maybeOf(context)?.changes
      ?..addListener(_reloadFromPage);
  }

  void _reloadFromPage() => _c.refresh();

  void _changed() {
    setState(() {});
    if (_c.opened?.node case final node?) widget.onNode?.call(node);
  }

  @override
  void didUpdateWidget(RoadmapPage old) {
    super.didUpdateWidget(old);
    // The browser's Back or a link changed the address under the page.
    if (widget.view == old.view) return;
    _view = _asked ?? _RoadmapView.progress;
    _leave();
  }

  void _leave() {
    if (widget.rootId != null) return;
    _left = (context.read<LoopFocus>(), widget.projectId, _view);
  }

  void _pick(_RoadmapView view) {
    setState(() => _view = view);
    _leave();
    _address();
  }

  /// Puts the view in the address, so a reload or a copied link keeps it. It
  /// takes the place of the last one: Back leaves the page.
  void _address() {
    final router = mounted ? GoRouter.maybeOf(context) : null;
    if (router == null || widget.embedded) return;
    final at = GoRouterState.of(context).uri;
    final to = at.replace(
      queryParameters: {...at.queryParametersAll, 'view': _view.name},
    );
    Router.neglect(context, () => router.replace<void>('$to'));
  }

  @override
  void dispose() {
    _pageChanges?.removeListener(_reloadFromPage);
    _lifecycle?.dispose();
    _c.dispose();
    super.dispose();
  }

  /// "New item": a top-level goal for a plan writer, or in an opened node a
  /// child of that node for whoever may write it.
  Future<void> _addRoot() async {
    final api = context.read<Session>().api;
    final t = context.read<Appearance>().t;
    final values = await showBlockForm(
      context: context,
      title: t(widget.rootId == null ? 'roadmap.newItem' : 'roadmap.addChild'),
      confirmLabel: t('roadmap.add'),
      fields: [
        BlockFormField(
          label: t('roadmap.titleLabel'),
          required: true,
          maxLength: 200,
        ),
      ],
      onSubmit: (values) => api.createRoadmapNode(
        widget.projectId,
        values.first.trim(),
        parentId: widget.rootId,
      ),
    );
    if (values != null && mounted) await _written();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final choices = _choices(l10n);
    // Four toggles plus four utility icons run off a phone's left edge, so
    // there the toggles move into the header; a window has no utility block.
    // Side by side, the Back block, four views and five icons need 144 more.
    final narrow = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow + 144;
    final header = _header(choices, narrow || widget.embedded);
    final body = _view == _RoadmapView.progress
        ? _progressBody(l10n)
        : _treeBody(l10n);
    // Progress and Bands scroll the header away with their content (roadmap
    // critique 2026-11-21); the canvas pans under a pinned one, which
    // scrolls itself past most of a short window.
    final page = _view == _RoadmapView.progress || _view == _RoadmapView.bands
        ? NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverToBoxAdapter(child: header),
            ],
            body: body,
          )
        : LayoutBuilder(
            builder: (context, box) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.6),
                  child: SingleChildScrollView(child: header),
                ),
                Expanded(child: body),
              ],
            ),
          );
    if (widget.embedded) return _windowBody(page);
    return AppScaffold(
      actions: narrow ? null : choices,
      body: RoadmapWindowLayer(
        projectId: widget.projectId,
        resolve: _resolve,
        changes: _c.changes,
        onWrite: _c.reload,
        child: Stack(
          children: [
            Positioned.fill(child: page),
            Positioned.fill(
              child: PlanCoach(
                controller: _c,
                ask: widget.ask == 'commit' ? l10n.t('plan.askCommit') : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Progress, Bands, Canvas, and Mine or the person in charge's.
  List<Widget> _choices(Appearance l10n) {
    final them = _theirs;
    return [
      for (final view in _RoadmapView.values)
        BlockChoice(
          label: l10n.t(
            switch (view) {
              _RoadmapView.progress => 'roadmap.viewProgress',
              _RoadmapView.bands => 'roadmap.viewBands',
              _RoadmapView.canvas => 'roadmap.viewCanvas',
              _RoadmapView.mine =>
                them == null ? 'roadmap.viewMine' : 'roadmap.viewTheirs',
            },
            {'name': them?.firstName},
          ),
          selected: _view == view,
          onTap: () => _pick(view),
        ),
    ];
  }

  /// The title block, then who else is here: one chip per user, however
  /// many sessions they hold open.
  Widget _header(List<Widget> choices, bool narrow) {
    final people = {for (final e in _c.presence) e.userId: e.name};
    final glance = _c.glance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RoadmapHeader(
          compact: narrow,
          top: widget.embedded ? Cobalt.space3 : 64,
          windowed: widget.embedded,
          viewChoices: choices,
          onAdd: (widget.rootId == null ? _c.projectEditor : _c.rootWritable)
              ? _addRoot
              : null,
          breadcrumb: _c.read == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RoadmapBreadcrumb(
                      projectId: widget.projectId,
                      read: _c.read!,
                      onAncestor: widget.onReroot,
                    ),
                    if (_c.opened?.node.prd != null)
                      PrdLinkButton(node: _c.opened!.node, onReload: _c.reload),
                  ],
                ),
          title: widget.rootId == null
              ? _c.opening?.title
              : _c.opened?.node.title,
          about: widget.rootId == null ? _c.opening?.description : null,
        ),
        if (people.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 6),
            child: Wrap(
              spacing: Cobalt.space2,
              children: [
                Icon(
                  Icons.groups_2_outlined,
                  size: 16,
                  color: Cobalt.of(context).brand,
                ),
                for (final name in people.values)
                  ShadeChip(label: name, tone: ShadeTone.neutral),
              ],
            ),
          ),
        if (glance != null)
          // Below the window layer, so a Now item opens in a window.
          Builder(
            builder: (context) => RoadmapLensBanner(
              glance: glance,
              full: widget.embedded,
              viewerId: context.read<Session>().user?.id ?? '',
              onOpen: (item) =>
                  RoadmapWindowScope.maybeOf(context)?.open(item.id),
            ),
          ),
      ],
    );
  }
}
