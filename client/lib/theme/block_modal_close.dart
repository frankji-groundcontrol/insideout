import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session/appearance.dart';
import 'block_button.dart';
import 'block_modal.dart';

/// Closes the dialog [context] stands in, once: a second click reaches a dialog
/// that is on its way out too, and a plain pop would then take the page. False
/// when it was not the one on top any more.
bool closeModal<T>(BuildContext context, [T? result]) {
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) {
    return false;
  }
  Navigator.of(context).pop(result);
  return true;
}

/// A footer button that closes its dialog with [result].
class ModalCloseButton extends StatelessWidget {
  const ModalCloseButton({
    super.key,
    required this.label,
    this.result,
    this.variant = BlockButtonVariant.secondary,
  });

  final String label;
  final Object? result;
  final BlockButtonVariant variant;

  @override
  Widget build(BuildContext context) => BlockButton(
    label: label,
    variant: variant,
    onPressed: () => closeModal(context, result),
  );
}

/// Around a dialog somebody types in: the first text field has the cursor, and
/// a click beside the dialog, Escape or the close block asks before changed
/// text is lost. While [busy] the text is on its way, so nothing is.
class KeepsText extends StatefulWidget {
  const KeepsText({super.key, required this.busy, required this.child});

  final bool Function() busy;
  final Widget child;

  @override
  State<KeepsText> createState() => _KeepsTextState();
}

class _KeepsTextState extends State<KeepsText> {
  String _before = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _before = _text;
      final first = _fields.where((f) => !f.readOnly).firstOrNull;
      first?.focusNode.requestFocus();
    });
  }

  List<EditableText> get _fields {
    final found = <EditableText>[];
    void visit(Element e) {
      if (e.widget case final EditableText field) found.add(field);
      e.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return found;
  }

  String get _text => [for (final f in _fields) f.controller.text].join('\n');

  Future<void> _leave() async {
    if (!widget.busy() && _text != _before) {
      final t = context.read<Appearance>().t;
      final go = await showBlockConfirm(
        context: context,
        title: t('prd.leaveTitle'),
        message: t('prd.leaveMessage'),
        confirmText: t('prd.leave'),
        cancelText: t('prd.stay'),
        danger: true,
      );
      if (!go) return;
    }
    if (mounted) closeModal<void>(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _leave();
    },
    child: widget.child,
  );
}
