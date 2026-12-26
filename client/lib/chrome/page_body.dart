import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/cobalt.dart';
import 'product_dock.dart';

/// The page area of the shell. It is one stop group for the Tab key, rolls
/// with the wheel from its side margins too, and calms what scrolls past the
/// floating chrome.
class PageBody extends StatefulWidget {
  const PageBody({
    super.key,
    required this.child,
    required this.docked,
    required this.topStrip,
    this.topBar,
  });

  final Widget child;

  /// Floats over the strip and the page.
  final Widget? topBar;

  /// Whether the dock floats over the bottom of the page.
  final bool docked;

  /// Height of the plain strip behind the top buttons; 0 leaves it out.
  final double topStrip;

  @override
  State<PageBody> createState() => _PageBodyState();
}

class _PageBodyState extends State<PageBody> {
  BuildContext? _scrolled;

  /// Pages centre a narrower scroll view, so the wheel did nothing over the
  /// margins. A scroll view under the pointer answers first and wins.
  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final inner = _scrolled;
    if (inner == null || !inner.mounted) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (e) {
      final position = Scrollable.maybeOf(inner)?.position;
      position?.pointerScroll((e as PointerScrollEvent).scrollDelta.dy);
    });
  }

  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _scrolled = n.context;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final ground = Cobalt.of(context).surfaceBase;
    return FocusTraversalGroup(
      policy: _AboveTheDock(widget.docked ? ProductDock.clearance : 0),
      child: Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerSignal: _onSignal,
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: _onMetrics,
                child: widget.child,
              ),
            ),
          ),
          if (widget.topStrip > 0)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top + widget.topStrip,
              child: IgnorePointer(child: ColoredBox(color: ground)),
            ),
          if (widget.topBar case final bar?) Positioned.fill(child: bar),
          if (widget.docked)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: ProductDock.height + Cobalt.space6,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.35, 1],
                      colors: [ground.withValues(alpha: 0), ground, ground],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What floats over the page: Tab reaches it after the page, not between two of
/// its parts that happen to lie above and below it.
class FloatsOverPage extends StatelessWidget {
  const FloatsOverPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Reading order, and a control reached with Tab never stops under the dock.
class _AboveTheDock extends ReadingOrderTraversalPolicy {
  _AboveTheDock(double covered)
    : super(
        requestFocusCallback:
            (node, {alignmentPolicy, alignment, duration, curve}) {
              FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
                node,
                alignmentPolicy: alignmentPolicy,
                alignment: alignment,
                duration: duration,
                curve: curve,
              );
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _lift(node, covered),
              );
            },
      );

  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) {
    final sorted = super.sortDescendants(descendants, currentNode).toList();
    bool floats(FocusNode n) =>
        n.context?.findAncestorWidgetOfExactType<FloatsOverPage>() != null;
    return [...sorted.where((n) => !floats(n)), ...sorted.where(floats)];
  }

  static void _lift(FocusNode node, double covered) {
    final context = node.context;
    if (context == null || !context.mounted) return;
    final position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (position == null) return;
    final hidden =
        node.rect.bottom - (MediaQuery.sizeOf(context).height - covered);
    // Something taller than the page keeps its beginning in view.
    final room = node.rect.top - covered;
    if (hidden <= 0 || room <= 0) return;
    position.jumpTo(
      (position.pixels + (hidden < room ? hidden : room)).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }
}
