import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// The route behind every block dialog. A closed dialog takes no more clicks:
/// a dialog button pops whatever is on top, so the second half of a double
/// click used to close the page beneath and leave the app white. Until the
/// closing animation ends the page beneath takes none either.
class BlockModalRoute<T> extends DialogRoute<T> {
  BlockModalRoute({
    required super.context,
    required WidgetBuilder builder,
    super.themes,
    super.barrierColor,
    super.barrierDismissible,
  }) : super(
         // Focus inside the dialog lets Escape close one without a field.
         builder: (context) => _OnlyWhileOpen(
           route: ModalRoute.of(context)!,
           child: _HoldsFocus(child: Builder(builder: builder)),
         ),
       );

  @override
  Widget buildModalBarrier() =>
      _OnlyWhileOpen(route: this, child: super.buildModalBarrier());

  @override
  Iterable<OverlayEntry> createOverlayEntries() => [
    OverlayEntry(
      builder: (_) => const ExcludeSemantics(
        child: AbsorbPointer(child: SizedBox.expand()),
      ),
    ),
    ...super.createOverlayEntries(),
  ];
}

/// Has the focus while no field inside has it: one that asks for it wins.
class _HoldsFocus extends StatefulWidget {
  const _HoldsFocus({required this.child});

  final Widget child;

  @override
  State<_HoldsFocus> createState() => _HoldsFocusState();
}

class _HoldsFocusState extends State<_HoldsFocus> {
  final _node = FocusNode(skipTraversal: true);

  @override
  void initState() {
    super.initState();
    // Behind a field's own autofocus, which asks after the frame as well.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      scheduleMicrotask(() {
        if (mounted) FocusScope.of(context).autofocus(_node);
      });
    });
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: _node, includeSemantics: false, child: widget.child);
}

/// Swallows pointers from the moment [route] is popped; an [IgnorePointer]
/// would wait for the next frame, which a fast second click beats.
class _OnlyWhileOpen extends SingleChildRenderObjectWidget {
  const _OnlyWhileOpen({required this.route, required super.child});

  final ModalRoute<Object?> route;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderOnlyWhileOpen(route);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderOnlyWhileOpen renderObject,
  ) => renderObject.route = route;
}

class _RenderOnlyWhileOpen extends RenderProxyBox {
  _RenderOnlyWhileOpen(this.route);

  ModalRoute<Object?> route;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      route.isActive
      ? super.hitTest(result, position: position)
      : size.contains(position);
}
