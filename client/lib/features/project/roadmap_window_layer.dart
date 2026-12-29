import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../api/models.dart';
import '../../theme/block_modal_close.dart';
import '../../theme/cobalt.dart';
import 'roadmap_page.dart';
import 'roadmap_window_frame.dart';
import 'roadmap_windows.dart';

/// How a node on the roadmap page, or in a window over it, opens its window:
/// [tap] / [open] open it immediately (0ms lag); [drill] opens its subtree
/// page (or re-roots locally when inside an embedded window/sheet).
class RoadmapWindowScope extends InheritedWidget {
  const RoadmapWindowScope({
    super.key,
    required this.tap,
    required this.open,
    required this.drill,
    required this.changes,
    this.embedded = false,
    this.onWrite,
    required super.child,
  });

  final VoidCallback? onWrite;
  final Listenable changes;
  final bool embedded;
  final void Function(String nodeId) tap;
  final void Function(String nodeId) open;
  final void Function(String nodeId) drill;

  /// Read at tap time, so the nodes do not rebuild with the layer.
  static RoadmapWindowScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RoadmapWindowScope>();

  @override
  bool updateShouldNotify(RoadmapWindowScope old) => false;
}

/// The roadmap page's window layer: [child] with the node windows floating
/// over it, each the node's own roadmap page embedded. Below the narrow
/// breakpoint a node opens as a full-screen sheet instead. Windows live with
/// the page, so another roadmap route closes them.
class RoadmapWindowLayer extends StatefulWidget {
  const RoadmapWindowLayer({
    super.key,
    required this.projectId,
    required this.resolve,
    required this.changes,
    this.onWrite,
    required this.child,
  });

  /// Handed to every window (RoadmapWindowScope).
  final VoidCallback? onWrite;

  /// The page's change ticks, handed to every window (RoadmapWindowScope).
  final Listenable changes;

  final String projectId;

  /// The loaded node for an id; null when the page has not loaded it.
  final Future<RoadmapNode?> Function(String nodeId) resolve;
  final Widget child;

  /// When Escape last closed a window: what lies below then stays open.
  static Duration? lastClosed;

  @override
  State<RoadmapWindowLayer> createState() => _RoadmapWindowLayerState();
}

class _RoadmapWindowLayerState extends State<RoadmapWindowLayer> {
  final _windows = RoadmapWindows();
  var _view = Size.zero;

  @override
  void initState() {
    super.initState();
    _windows.addListener(_changed);
    HardwareKeyboard.instance.addHandler(_key);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    _windows.dispose();
    super.dispose();
  }

  /// Escape closes the front window while the page is the top route, so an
  /// open menu or dialog takes it first.
  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final closed = _windows.closeFront();
    if (closed) RoadmapWindowLayer.lastClosed = e.timeStamp;
    return closed;
  }

  /// Single tap opens the node window immediately (0ms lag).
  void _tap(String id) => _open(id);

  Future<void> _open(String id) async {
    final found = await widget.resolve(id);
    if (!mounted || found == null) return;
    if (MediaQuery.sizeOf(context).width < Cobalt.bpNarrow) {
      return _sheet(found);
    }
    _windows.open(found, _view);
  }

  /// Re-roots window [id] locally at [to] (guarding self-reroot and failed lookups).
  Future<void> _reroot(String id, String to) async {
    if (id == to) return;
    final found = await widget.resolve(to);
    if (found != null && mounted) _windows.reroot(id, found);
  }

  void _drill(String id) => GoRouter.maybeOf(
    context,
  )?.go('/projects/${widget.projectId}/roadmap/$id');

  /// The narrow screen's window: the same chrome and page, full screen,
  /// with no drag or resize; branches and breadcrumbs re-root it in place.
  Future<void> _sheet(RoadmapNode first) {
    var node = first;
    return showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Future<void> rerootSheet(String to) async {
            if (to == node.id) return;
            final found = await widget.resolve(to);
            if (found != null && ctx.mounted) {
              setSheet(() => node = found);
            }
          }

          return _scope(
            Dialog.fullscreen(
              child: RoadmapWindowFrame(
                node: node,
                onClose: () => closeModal<void>(ctx),
                onOpenRoadmap: () {
                  if (closeModal<void>(ctx)) _drill(node.id);
                },
                body: _page(
                  node,
                  rerootSheet,
                  onNode: (read) {
                    if (ctx.mounted && read.id == node.id) {
                      setSheet(() => node = read);
                    }
                  },
                  onDeleted: () => closeModal<void>(ctx),
                ),
              ),
            ),
            embedded: true,
            drillOverride: rerootSheet,
            openOverride: rerootSheet,
          );
        },
      ),
    );
  }

  /// [node]'s own roadmap page, embedded; its breadcrumb calls [reroot].
  Widget _page(
    RoadmapNode node,
    void Function(String to) reroot, {
    required void Function(RoadmapNode node) onNode,
    required VoidCallback onDeleted,
  }) => RoadmapPage(
    key: ValueKey('roadmap-window-page-${node.id}'),
    projectId: widget.projectId,
    rootId: node.id,
    embedded: true,
    onReroot: reroot,
    onNode: onNode,
    onDeleted: onDeleted,
  );

  Widget _window(RoadmapWindow w) {
    final id = w.node.id;
    return Positioned.fromRect(
      key: ValueKey('roadmap-window-slot-$id'),
      rect: w.rect,
      child: RoadmapWindowFrame(
        node: w.node,
        onFocus: () => _windows.focus(id),
        onClose: () => _windows.close(id),
        onOpenRoadmap: () => _drill(id),
        onMove: (d) => _windows.move(id, d, _view),
        onResize: (d) => _windows.resize(id, d, _view),
        body: _scope(
          _page(
            w.node,
            (to) => _reroot(id, to),
            onNode: _windows.refresh,
            onDeleted: () => _windows.close(id),
          ),
          embedded: true,
          drillOverride: (to) => _reroot(id, to),
        ),
      ),
    );
  }

  Widget _scope(
    Widget child, {
    bool embedded = false,
    void Function(String nodeId)? drillOverride,
    void Function(String nodeId)? openOverride,
  }) => RoadmapWindowScope(
    tap: embedded ? (drillOverride ?? _drill) : _tap,
    open: openOverride ?? _open,
    drill: drillOverride ?? _drill,
    embedded: embedded,
    changes: widget.changes,
    onWrite: widget.onWrite,
    child: child,
  );

  @override
  Widget build(BuildContext context) => _scope(
    LayoutBuilder(
      builder: (context, box) {
        _view = box.biggest;
        return Stack(
          children: [
            Positioned.fill(child: widget.child),
            for (final w in _windows.windows) _window(w),
          ],
        );
      },
    ),
  );
}
