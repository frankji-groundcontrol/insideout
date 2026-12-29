import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_form.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_chip.dart';
import '../../widgets/guarded_action.dart';
import '../access/ask_access.dart';
import 'plan_coach.dart';
import 'roadmap_band_scaffold.dart';
import 'roadmap_bands.dart';
import 'roadmap_bookmarks_bar.dart';
import 'roadmap_breadcrumb.dart';
import 'roadmap_canvas.dart';
import 'roadmap_controller.dart';
import 'roadmap_glance_lines.dart';
import 'roadmap_header.dart';
import 'roadmap_lens_banner.dart';
import 'roadmap_lone_root_anchor.dart';
import 'roadmap_node_card.dart';
import 'roadmap_node_detail.dart';
import 'roadmap_progress_view.dart';
import 'roadmap_step_add.dart';
import 'roadmap_step_flow.dart';
import 'roadmap_tree.dart';
import 'roadmap_window_layer.dart';
import 'roadmap_prd_link.dart';

part 'roadmap_page_task.dart';
part 'roadmap_page_address.dart';
part 'roadmap_page_header.dart';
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
    if (!widget.embedded) _c.changes.addListener(_onRoadmapStreamChange);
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
  void _onRoadmapStreamChange() {
    if (mounted) context.read<BookmarksController?>()?.refresh();
  }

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

  @override
  void dispose() {
    _pageChanges?.removeListener(_reloadFromPage);
    if (!widget.embedded) _c.changes.removeListener(_onRoadmapStreamChange);
    _lifecycle?.dispose();
    _c.dispose();
    super.dispose();
  }

  /// "New item": on a project with a single implicit root on Canvas, adds
  /// under that lone root (matching "+ Next step") so adding never collapses
  /// the canvas; otherwise adds under [rootId] (null: top-level goal).
  /// Never silently falls back to creating a second root if the read failed.
  Future<void> _addRoot() async {
    final api = context.read<Session>().api;
    final t = context.read<Appearance>().t;
    String? targetParent = widget.rootId;
    if (targetParent == null && _view == _RoadmapView.canvas) {
      final List<RoadmapNode> all;
      try {
        all = await _c.nodes;
      } on Object {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t('home.partial'))),
          );
        }
        return;
      }
      final lone = loneRootOf(all);
      if (lone != null) {
        if (!lone.canWrite) return;
        targetParent = lone.id;
      }
    }
    if (!mounted) return;
    final values = await showBlockForm(
      context: context,
      title: t(targetParent == null ? 'roadmap.newItem' : 'roadmap.addChild'),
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
        parentId: targetParent,
      ),
    );
    if (values != null && mounted) await _written();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    // A task with nothing below it has no roadmap to view, a closed page none
    // to show.
    final task = widget.embedded ? null : _c.single;
    final plain = task != null || _c.closed;
    final choices = plain ? const <Widget>[] : _choices(l10n);
    // Four toggles plus four utility icons run off a phone's left edge, so
    // there the toggles move into the header; a window has no utility block.
    // Side by side, the Back block, four views and five icons need 144 more.
    final narrow = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow + 144;
    final header = _header(choices, narrow || widget.embedded);
    final body = task != null
        ? _task(task, [task])
        : _view == _RoadmapView.progress
        ? _progressBody(l10n)
        : _treeBody(l10n);
    // Progress and Bands scroll the header away with their content (roadmap
    // critique 2026-11-21); the canvas pans under a pinned one, which
    // scrolls itself past most of a short window.
    final page =
        plain || _view == _RoadmapView.progress || _view == _RoadmapView.bands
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
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.4),
                  child: SingleChildScrollView(child: header),
                ),
                Expanded(child: body),
              ],
            ),
          );
    if (widget.embedded) return _windowBody(page);
    return AppScaffold(
      actions: narrow || plain ? null : choices,
      body: RoadmapWindowLayer(
        projectId: widget.projectId,
        resolve: _resolve,
        changes: _c.changes,
        onWrite: _c.reload,
        child: Stack(
          children: [
            Positioned.fill(child: page),
            if (!_c.closed)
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
}
