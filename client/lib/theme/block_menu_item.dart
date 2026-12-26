import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The row of every `PopupMenuButton`. The first one takes the focus when the
/// menu opens, so Escape and Enter reach it with a screen reader on too, and
/// the arrow keys walk the rows, which browsers keep for scrolling.
class BlockMenuItem<T> extends PopupMenuItem<T> {
  const BlockMenuItem({
    super.key,
    super.value,
    super.enabled,
    required super.child,
  });

  @override
  PopupMenuItemState<T, BlockMenuItem<T>> createState() =>
      _BlockMenuItemState<T>();
}

class _BlockMenuItemState<T> extends PopupMenuItemState<T, BlockMenuItem<T>> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final menu = FocusScope.of(context);
      if (menu.focusedChild == null) {
        menu.traversalDescendants.firstOrNull?.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
          FocusScope.of(context).nextFocus(),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
          FocusScope.of(context).previousFocus(),
    },
    child: super.build(context),
  );
}
