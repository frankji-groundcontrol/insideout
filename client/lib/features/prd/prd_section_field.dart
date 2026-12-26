import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../theme/block_focus.dart';
import '../../theme/cobalt.dart';
import '../../widgets/rich_markdown.dart';
import 'prd_tap_offset.dart';

/// In-card editor: the card is the block, so the field stays flat and lights a
/// cobalt edge on focus instead of stacking a second border and cast inside it.
/// With [markdown] it shows the text as it reads, and a tap edits its source.
class FlatEditor extends StatefulWidget {
  const FlatEditor({
    super.key,
    required this.controller,
    required this.style,
    required this.label,
    this.hint,
    this.minLines = 1,
    this.maxLines = 1,
    this.onSubmitted,
    this.markdown = false,
    this.readOnly = false,
  });

  /// How far in the text stands from the field's own edge.
  static const inset = Cobalt.space2 + Cobalt.borderContainer;

  final TextEditingController? controller;
  final TextStyle style;

  /// Its name for a screen reader; on the page a heading says it.
  final String label;

  /// What belongs in the field, shown while it is empty; the muted style
  /// comes from the theme's input decoration.
  final String? hint;
  final int minLines;
  final int? maxLines;

  /// Enter submits: the text is one paragraph, however many lines it takes.
  final ValueChanged<String>? onSubmitted;
  final bool markdown;

  /// For someone who may read the PRD but not change it.
  final bool readOnly;

  @override
  State<FlatEditor> createState() => _FlatEditorState();
}

class _FlatEditorState extends State<FlatEditor> {
  final node = FocusNode();
  bool editing = false;

  @override
  void initState() {
    super.initState();
    node.addListener(_onFocus);
  }

  void _onFocus() {
    if (mounted) setState(() => editing = node.hasFocus);
  }

  void _edit([Offset? tap]) {
    if (widget.readOnly) return;
    if (tap != null) {
      // Where they tapped, not at the end, which may be screens away.
      widget.controller!.selection = TextSelection.collapsed(
        offset: sourceOffsetAt(
          context.findRenderObject()! as RenderBox,
          tap,
          widget.controller!.text,
        ),
      );
    }
    setState(() => editing = true);
    node.requestFocus();
  }

  @override
  void dispose() {
    node
      ..removeListener(_onFocus)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (!widget.markdown || controller == null) return _field(context);
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => editing || value.text.trim().isEmpty
          ? _field(context)
          : _reading(context, value.text),
    );
  }

  Widget _reading(BuildContext context, String text) => widget.readOnly
      ? _shown(context, text)
      : Tooltip(
          message: context.watch<Appearance>().t('prd.editSection'),
          waitDuration: const Duration(milliseconds: 600),
          child: Semantics(
            container: true,
            label: widget.label,
            child: BlockFocus(
              onActivate: _edit,
              child: MouseRegion(
                cursor: SystemMouseCursors.text,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _edit(d.globalPosition),
                  child: _shown(context, text),
                ),
              ),
            ),
          ),
        );

  Widget _shown(BuildContext context, String text) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(
      horizontal: FlatEditor.inset,
      vertical: Cobalt.space1 + Cobalt.borderContainer,
    ),
    child: RichMarkdown(
      text,
      style: widget.style.copyWith(color: Cobalt.of(context).fgPrimary),
    ),
  );

  Widget _field(BuildContext context) {
    final palette = Cobalt.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: node.hasFocus ? palette.brand : Colors.transparent,
          width: Cobalt.borderContainer,
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space2,
        vertical: Cobalt.space1,
      ),
      child: Semantics(
        label: widget.label,
        child: TextField(
          controller: widget.controller,
          focusNode: node,
          readOnly: widget.readOnly,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          style: widget.style.copyWith(color: palette.fgPrimary),
          onSubmitted: widget.onSubmitted,
          keyboardType: widget.onSubmitted == null ? null : TextInputType.text,
          textInputAction: widget.onSubmitted == null
              ? null
              : TextInputAction.done,
          inputFormatters: [
            if (widget.onSubmitted != null)
              FilteringTextInputFormatter.singleLineFormatter,
          ],
          // The line being typed stays clear of the save bar and the dock.
          scrollPadding: const EdgeInsets.fromLTRB(
            20,
            AppScaffold.utilityHeight + Cobalt.space10 + Cobalt.space3,
            20,
            ProductDock.clearance,
          ),
          decoration: InputDecoration(
            hintText: widget.hint,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isDense: true,
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ),
    );
  }
}
