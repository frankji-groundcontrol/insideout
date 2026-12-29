part of 'roadmap_page.dart';

/// A node without sub-tasks, in its window or on its own page: there is no
/// roadmap to show, so it shows the task itself, with Edit at hand.
extension _RoadmapTask on _RoadmapPageState {
  Widget _windowBody(Widget page) => FutureBuilder(
    future: _c.nodes,
    builder: (context, snap) {
      final all = snap.data;
      if (all == null && !snap.hasError) return const BlockLoading();
      return all?.length == 1 ? _task(all!.single, all) : page;
    },
  );

  Widget _task(RoadmapNode node, List<RoadmapNode> all) {
    final t = context.watch<Appearance>().t;
    final glance = _c.glance;
    final menu = RoadmapNodeMenu(
      projectId: widget.projectId,
      node: node,
      onReload: _written,
      descendants: 0,
      moves: (up: null, down: null),
      planWriter: _c.planWriter,
      parentWritable: roadmapParentWritable(
        all,
        node,
        projectEditor: _c.projectEditor,
      ),
      inheritedOwner: _inherited(node, all),
      openedRoot: true,
      onDeleted: !widget.embedded
          ? null
          : () {
              RoadmapWindowScope.maybeOf(context)?.onWrite?.call();
              widget.onDeleted?.call();
            },
    );
    return ListView(
      padding: widget.embedded
          ? const EdgeInsets.all(20)
          : const EdgeInsets.fromLTRB(24, 8, 24, ProductDock.clearance),
      children: [
        // The page's header names the task and what it hangs from.
        if (widget.embedded && _c.read != null)
          RoadmapBreadcrumb(
            projectId: widget.projectId,
            read: _c.read!,
            onAncestor: widget.onReroot,
          ),
        for (final part in [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: Cobalt.space2,
                  runSpacing: Cobalt.space2,
                  children: [
                    if (node.canWrite) ...[
                      BlockButton(
                        label: t('roadmap.edit'),
                        icon: Icons.edit_outlined,
                        onPressed: () => menu.edit(context),
                      ),
                      BlockButton(
                        label: t('roadmap.addChild'),
                        icon: Icons.add,
                        variant: BlockButtonVariant.secondary,
                        onPressed: _addRoot,
                      ),
                    ],
                  ],
                ),
              ),
              menu,
            ],
          ),
          const SizedBox(height: Cobalt.space4),
          RoadmapNodeDetailBody(
            node: node,
            inheritedOwner: _inherited(node, all),
            onReload: _written,
          ),
          if (glance != null) ...[
            const SizedBox(height: Cobalt.space4),
            RoadmapGlanceLines(
              now: const [],
              waitsOn: glance.waitsOn,
              blocking: glance.blocking,
              full: true,
            ),
          ],
        ])
          RoadmapBandScaffold.capped(part),
      ],
    );
  }

  /// After a write in a window: the page below it holds its own copy.
  Future<void> _written() async {
    RoadmapWindowScope.maybeOf(context)?.onWrite?.call();
    await _c.reload();
  }
}
