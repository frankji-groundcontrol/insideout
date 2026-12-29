part of 'roadmap_page.dart';

/// Header block builder split from roadmap_page.dart to keep each file focused
/// and well under the shared line budget.
extension _RoadmapPageHeader on _RoadmapPageState {
  Widget _header(List<Widget> choices, bool narrow) {
    final people = {for (final e in _c.presence) e.userId: e.name};
    final task = !widget.embedded && _c.single != null;
    final glance = task ? null : _c.glance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RoadmapHeader(
          compact: narrow,
          top: widget.embedded
              ? Cobalt.space3
              : MediaQuery.paddingOf(context).top +
                    AppScaffold.utilityHeight +
                    Cobalt.space2,
          windowed: widget.embedded,
          viewChoices: choices,
          onAdd:
              !task &&
                  !_c.closed &&
                  (widget.rootId == null ? _c.projectEditor : _c.rootWritable)
              ? _addRoot
              : null,
          bookmarkAction: widget.rootId != null && !_c.closed
              ? RoadmapBookmarkButton(nodeId: widget.rootId!)
              : null,
          breadcrumb: _c.read == null
              ? null
              : Padding(
                  // Reserve clear horizontal space for the floating CoachBubble on phones.
                  padding: EdgeInsets.only(
                    right: !widget.embedded && narrow ? 64 : 0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RoadmapBreadcrumb(
                        projectId: widget.projectId,
                        read: _c.read!,
                        onAncestor: widget.onReroot,
                      ),
                      if (_c.opened?.node.prd != null)
                        PrdLinkButton(
                          node: _c.opened!.node,
                          onReload: _c.reload,
                        ),
                    ],
                  ),
                ),
          title: widget.rootId == null
              ? _c.opening?.title
              : _c.opened?.node.title,
          about: widget.rootId == null ? _c.opening?.description : null,
        ),
        if (!widget.embedded && !_c.closed)
          RoadmapBookmarksBar(
            projectId: widget.projectId,
            rootId: widget.rootId,
            view: _view.name,
          ),
        if (people.isNotEmpty) _presenceBar(people),
        if (glance != null)
          Builder(
            builder: (context) {
              final opened = _c.opened?.node;
              final isDelegated =
                  widget.rootId != null &&
                  opened != null &&
                  opened.canWrite &&
                  !_c.planWriter &&
                  !opened.parentWritable;
              return RoadmapLensBanner(
                glance: glance,
                full: widget.embedded,
                viewerId: context.read<Session>().user?.id ?? '',
                delegatedHint: isDelegated
                    ? context.read<Appearance>().t('roadmap.delegatedLeadHint')
                    : null,
                onOpen: (item) =>
                    RoadmapWindowScope.maybeOf(context)?.open(item.id),
              );
            },
          ),
      ],
    );
  }
}
