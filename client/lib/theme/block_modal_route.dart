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
           child: Focus(
             autofocus: true,
             skipTraversal: true,
             includeSemantics: false,
             child: Builder(builder: builder),
           ),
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
