part of 'roadmap_page.dart';

/// The roadmap page's view bodies: the Progress reading, and the Bands,
/// Canvas and Mine views over the node list.
extension _RoadmapViews on _RoadmapPageState {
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

  /// Loading, an error, or a page that is closed to the reader.
  Widget _gate(AsyncSnapshot<Object?> snap) => pageGate(
    snap,
    _c.reload,
    kind: widget.rootId == null ? PageKind.project : PageKind.task,
    id: widget.rootId ?? widget.projectId,
  );

  Widget _progressBody(Appearance l10n) {
    return FutureBuilder(
      future: _c.progress,
      builder: (context, snap) {
        final progress = _c.liveProgress ?? snap.data;
        if (progress == null) {
          return _gate(snap);
        }
        // Progress lists only dated work, so an empty one does
        // not mean there are no goals.
        return FutureBuilder(
          future: _c.nodes,
          builder: (context, nodes) {
            final all = nodes.data ?? const <RoadmapNode>[];
            final byId = {for (final n in all) n.id: n};
            final parentIds = {
              for (final n in all)
                if (n.parentId != null) n.parentId!,
            };
            return RoadmapProgressView(
              docked: !widget.embedded,
              progress: progress,
              more: _unlisted(all, progress),
              onMore: () => _pick(_RoadmapView.bands),
              ownerOf: (id) {
                final node = byId[id];
                return node == null
                    ? null
                    : roadmapOwnerLabel(l10n.t, node, _inherited(node, all));
              },
              isBranch: (id) => id != widget.rootId && parentIds.contains(id),
              // Blank until the goals are known, so the wrong
              // sentence never flashes.
              emptyLabel: nodes.hasData
                  ? l10n.t(
                      all.isEmpty ? 'roadmap.empty' : 'roadmap.noneScheduled',
                    )
                  : '',
            );
          },
        );
      },
    );
  }

  /// How many of [all], the opened node aside, no list of [progress] shows.
  int _unlisted(List<RoadmapNode> all, RoadmapProgress progress) {
    final listed = {
      widget.rootId,
      for (final items in [
        progress.now,
        progress.needsDeadline,
        progress.next,
        progress.doneItems,
      ])
        for (final i in items) i.id,
    };
    return all.where((n) => !listed.contains(n.id)).length;
  }

  Widget _treeBody(Appearance l10n) {
    return FutureBuilder(
      future: _c.nodes,
      builder: (context, snap) {
        if (!snap.hasData) {
          return _gate(snap);
        }
        if (snap.data!.isEmpty) {
          return BlockEmpty(
            icon: Icons.account_tree_outlined,
            body: l10n.t('roadmap.empty'),
          );
        }
        if (_view == _RoadmapView.bands) {
          // The reading the Progress tab shows, so a reload or
          // a quiet stream cannot make the two disagree.
          return FutureBuilder(
            future: _c.progress,
            builder: (context, ps) {
              final progress = _c.liveProgress ?? ps.data;
              if (progress == null && !ps.hasError) {
                return const BlockLoading();
              }
              return RoadmapBands(
                docked: !widget.embedded,
                projectId: widget.projectId,
                nodes: snap.data!,
                onReload: _c.reload,
                progress: progress,
                planWriter: _c.planWriter,
                card: (n) => _card(n, snap.data!, compact: true),
              );
            },
          );
        }
        // Someone else's view holds their nodes across the whole project,
        // not only the opened tree.
        if (_view == _RoadmapView.mine && _theirs != null) {
          return FutureBuilder(
            future: _c.projectNodes,
            builder: (context, ps) => ps.hasData
                ? _canvasBody(ps.data!, l10n)
                : readGate(ps, _c.reload),
          );
        }
        return _canvasBody(snap.data!, l10n);
      },
    );
  }

  /// The Canvas over [all]: the steps, or Mine's (or theirs) owned roots.
  Widget _canvasBody(List<RoadmapNode> all, Appearance l10n) {
    // Mine's steps are the topmost nodes the caller, or on someone
    // else's node its person in charge, owns; under an ancestor they
    // own, the whole opened tree is theirs. The steps still read the
    // whole list for links and counts.
    final them = _theirs;
    final uid = them?.userId ?? context.read<Session>().user?.id ?? '';
    final mine = _view == _RoadmapView.mine;
    final shown = mine ? _c.mine(all, uid) : all;
    if (shown.isEmpty) {
      return BlockEmpty(
        icon: Icons.person_outline,
        body: them == null
            ? l10n.t('roadmap.mineEmpty')
            : l10n.t('roadmap.theirsEmpty', {'name': them.firstName}),
      );
    }
    final steps = mine
        ? roadmapOpenFirst(roadmapRoots(shown))
        : roadmapSteps(all);
    final layer = mine ? null : _layerParent(steps, all);
    final loneRoot = !mine && widget.rootId == null ? loneRootOf(all) : null;
    final canvas = RoadmapCanvas(
      // Mine shows other steps, so it keeps a zoom of its own.
      key: ValueKey(mine),
      projectId: widget.projectId,
      steps: steps,
      all: all,
      titles: {
        ..._c.outsideTitles,
        for (final n in all) ...{
          n.id: n.title,
          for (final w in n.restrictedWaits) w.id: roadmapLinkName(l10n.t, w),
        },
      },
      inheritedOwner: (n) => _inherited(n, all),
      menu: (n, {addAfter, addParallel}) => RoadmapNodeMenu(
        projectId: widget.projectId,
        node: n,
        onReload: _c.reload,
        descendants: roadmapDescendantCount(all, n),
        planWriter: _c.planWriter,
        parentWritable:
            n.parentWritable ||
            roadmapParentWritable(all, n, projectEditor: _c.projectEditor),
        inheritedOwner: _inherited(n, all),
        moves: roadmapMoves(all, n),
        openedRoot: n.id == widget.rootId,
        onAddAfter: addAfter,
        onAddParallel: addParallel,
        onDeleted: widget.embedded && n.id == widget.rootId
            ? () {
                RoadmapWindowScope.maybeOf(context)?.onWrite?.call();
                widget.onDeleted?.call();
              }
            : null,
      ),
      onAddStep: layer == null
          ? null
          : (heading, after, before) => addRoadmapStep(
              context,
              projectId: widget.projectId,
              parentId: layer.id,
              heading: heading,
              after: after,
              before: before,
              onReload: _c.reload,
            ),
      onLink: (from, to) async {
        final api = context.read<Session>().api;
        final done = await guardWrite(
          context,
          () => api.addRoadmapDependency(to.id, from.id),
        );
        if (done && mounted) await _c.reload();
      },
      // Shared cursors live in the steps' flow; Mine lays out other
      // steps, so it neither sends nor shows them.
      onCursor: mine ? null : _c.sendCursor,
      cursors: mine ? const [] : _c.cursors.values.toList(),
      docked: !widget.embedded,
    );
    if (loneRoot == null) return canvas;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RoadmapLoneRootAnchor(
          projectId: widget.projectId,
          root: loneRoot,
          all: all,
          planWriter: _c.planWriter,
          projectEditor: _c.projectEditor,
          inheritedOwner: _inherited(loneRoot, all),
          onReload: _c.reload,
        ),
        Expanded(child: canvas),
      ],
    );
  }

  /// The parent a new step of the shown layer goes under (id null: a
  /// top-level goal), when the caller may write there. Null on an opened
  /// leaf, whose only step is the node itself.
  ({String? id})? _layerParent(List<RoadmapNode> steps, List<RoadmapNode> all) {
    if (steps.isEmpty || steps.first.id == widget.rootId) return null;
    final id = steps.first.parentId;
    final writable = id == null
        ? _c.projectEditor
        : all.any((n) => n.id == id && n.canWrite);
    return writable ? (id: id) : null;
  }

  /// The opened node's person in charge when that is someone else: the
  /// fourth toggle is then theirs.
  RoadmapInCharge? get _theirs {
    final who = _c.glance?.inCharge;
    final uid = context.read<Session>().user?.id ?? '';
    return who == null || who.userId.isEmpty || who.userId == uid ? null : who;
  }

  /// The loaded node [id] for its window: from the shown tree, falling back
  /// lazily to the whole project only when not found locally.
  Future<RoadmapNode?> _resolve(String id) async {
    final local = await _c.nodes.catchError((_) => <RoadmapNode>[]);
    if (!mounted) return null;
    final hit = local.where((n) => n.id == id).firstOrNull;
    if (hit != null || widget.rootId == null) return hit;
    final all = await _c.projectNodes.catchError((_) => <RoadmapNode>[]);
    if (!mounted) return null;
    return all.where((n) => n.id == id).firstOrNull;
  }

  /// The owner [node] holds through an ancestor, read against every loaded
  /// node [all] and, in an opened tree, the ancestors above it.
  ({String name, String via})? _inherited(
    RoadmapNode node,
    List<RoadmapNode> all,
  ) => roadmapInheritedOwner(
    all,
    node,
    above: _c.opened?.ancestors ?? const [],
    names: _c.names,
  );

  /// One node's card, read against every loaded node [all] and, in an
  /// opened tree, the ancestors above it.
  Widget _card(
    RoadmapNode node,
    List<RoadmapNode> all, {
    bool compact = false,
  }) => RoadmapNodeCard(
    projectId: widget.projectId,
    node: node,
    onReload: _c.reload,
    compact: compact,
    descendants: roadmapDescendantCount(all, node),
    planWriter: _c.planWriter,
    parentWritable:
        node.parentWritable ||
        roadmapParentWritable(all, node, projectEditor: _c.projectEditor),
    inheritedOwner: _inherited(node, all),
    moves: roadmapMoves(all, node),
    openedRoot: node.id == widget.rootId,
    onDeleted: widget.embedded && node.id == widget.rootId
        ? () {
            RoadmapWindowScope.maybeOf(context)?.onWrite?.call();
            widget.onDeleted?.call();
          }
        : null,
  );

  Widget _presenceBar(Map<String, String> people) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
    child: RoadmapBandScaffold.capped(
      Wrap(
        spacing: Cobalt.space2,
        children: [
          Icon(
            Icons.groups_2_outlined,
            size: 16,
            color: Cobalt.of(context).fgBrand,
          ),
          for (final name in people.values)
            ShadeChip(label: name, tone: ShadeTone.neutral),
        ],
      ),
    ),
  );
}
