import 'dart:async';

import 'package:flutter/material.dart';

import 'block_focus.dart';
import 'cobalt.dart';
import 'cobalt_theme.dart';

part 'block_field_frame.dart';

/// Single-line raised field — fixed 44 (dense 40), label above, no Material
/// floating label. Fields with [obscure] set get a built-in visibility toggle.
class BlockField extends StatefulWidget {
  const BlockField({
    super.key,
    this.label,
    this.controller,
    this.focusNode,
    this.hint,
    this.helper,
    this.errorText,
    this.enabled = true,
    this.obscure = false,
    this.revealLabel,
    this.hideLabel,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.autofocus = false,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.dense = false,
  });

  final String? label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final String? helper;
  final String? errorText;
  final bool enabled;
  final bool obscure;
  final String? revealLabel;
  final String? hideLabel;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool autofocus;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool dense;

  @override
  State<BlockField> createState() => _BlockFieldState();
}

class _BlockFieldState extends State<BlockField> {
  var _revealed = false;

  void _toggleReveal() => setState(() => _revealed = !_revealed);

  /// Enter drops the cursor; it comes back, so a refusal can be typed over.
  /// Holding on to it instead loses the browser's own focus.
  void _submit(String text, FocusNode? node) {
    widget.onSubmitted!(text);
    if ((widget.textInputAction ?? TextInputAction.done) !=
        TextInputAction.done) {
      return;
    }
    // The browser needs to see it leave before it can come back.
    _back?.cancel();
    _back = Timer(const Duration(milliseconds: 100), () {
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (FocusScope.of(context).focusedChild == null) node?.requestFocus();
    });
  }

  Timer? _back;

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final decoration = InputDecoration(
      hintText: widget.hint,
      hintStyle: _inputStyle(palette).copyWith(color: palette.fgMuted),
      counterText: '',
      filled: false,
      isDense: true,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(horizontal: Cobalt.space3),
    );
    return _FieldFrame(
      label: widget.label,
      helper: widget.helper,
      errorText: widget.errorText,
      enabled: widget.enabled,
      focusNode: widget.focusNode,
      box: (context, border, node) => Container(
        height: widget.dense ? Cobalt.controlHeightDense : Cobalt.controlHeight,
        alignment: Alignment.center,
        decoration: _fieldDecoration(context, border),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: node,
                enabled: widget.enabled,
                obscureText: widget.obscure && !_revealed,
                keyboardType: widget.keyboardType,
                textInputAction: widget.textInputAction,
                autofillHints: widget.autofillHints,
                autofocus: widget.autofocus,
                maxLength: widget.maxLength,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted == null
                    ? null
                    : (text) => _submit(text, node),
                style: _inputStyle(palette),
                decoration: decoration,
              ),
            ),
            if (widget.obscure)
              _RevealToggle(
                revealed: _revealed,
                enabled: widget.enabled,
                label: _revealed ? widget.hideLabel : widget.revealLabel,
                onPressed: _toggleReveal,
              ),
          ],
        ),
      ),
    );
  }
}

class _RevealToggle extends StatelessWidget {
  const _RevealToggle({
    required this.revealed,
    required this.enabled,
    required this.label,
    required this.onPressed,
  });

  final bool revealed;
  final bool enabled;
  final String? label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final control = BlockFocus(
      enabled: enabled,
      onActivate: onPressed,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: enabled ? onPressed : null,
          behavior: HitTestBehavior.opaque,
          child: Semantics(
            button: true,
            enabled: enabled,
            label: label,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Cobalt.space3),
              child: Icon(
                revealed
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 18,
                color: palette.fgSecondary,
              ),
            ),
          ),
        ),
      ),
    );
    if (label == null || label!.isEmpty) return control;
    return Tooltip(message: label!, excludeFromSemantics: true, child: control);
  }
}

/// Multi-line raised field — grows by lines instead of a fixed height.
class BlockTextarea extends StatelessWidget {
  const BlockTextarea({
    super.key,
    this.label,
    this.controller,
    this.focusNode,
    this.hint,
    this.errorText,
    this.enabled = true,
    this.minLines = 2,
    this.maxLines = 6,
    this.maxLength,
    this.onChanged,
  });

  final String? label;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final String? errorText;
  final bool enabled;
  final int minLines;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return _FieldFrame(
      label: label,
      errorText: errorText,
      enabled: enabled,
      focusNode: focusNode,
      box: (context, border, node) => Container(
        decoration: _fieldDecoration(context, border),
        child: TextField(
          controller: controller,
          focusNode: node,
          enabled: enabled,
          minLines: minLines,
          maxLines: maxLines,
          maxLength: maxLength,
          onChanged: onChanged,
          style: _inputStyle(palette),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: _inputStyle(palette).copyWith(color: palette.fgMuted),
            counterText: '',
            filled: false,
            isDense: true,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: Cobalt.space3,
              vertical: Cobalt.space2,
            ),
          ),
        ),
      ),
    );
  }
}

/// Raised dropdown — fixed 44 (dense 40), same shell grammar as [BlockField].
class BlockSelect<T> extends StatelessWidget {
  const BlockSelect({
    super.key,
    required this.value,
    required this.options,
    this.label,
    this.placeholder,
    this.errorText,
    this.onChanged,
    this.enabled = true,
    this.dense = false,
  });

  final T? value;
  final List<({T value, String label})> options;
  final String? label;
  final String? placeholder;
  final String? errorText;
  final ValueChanged<T?>? onChanged;
  final bool enabled;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return _FieldFrame(
      label: label,
      errorText: errorText,
      enabled: enabled,
      box: (context, border, _) => MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: Container(
          height: dense ? Cobalt.controlHeightDense : Cobalt.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: Cobalt.space3),
          alignment: Alignment.center,
          decoration: _fieldDecoration(context, border),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: options.any((o) => o.value == value) ? value : null,
              isExpanded: true,
              isDense: true,
              borderRadius: BorderRadius.circular(Cobalt.radiusControl),
              hint: placeholder == null
                  ? null
                  : Text(
                      placeholder!,
                      style: _inputStyle(
                        palette,
                      ).copyWith(color: palette.fgMuted),
                    ),
              dropdownColor: palette.surfaceRaised,
              iconEnabledColor: palette.fgSecondary,
              style: _inputStyle(palette),
              items: [
                for (final option in options)
                  DropdownMenuItem<T>(
                    value: option.value,
                    child: Text(option.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: enabled ? onChanged : null,
            ),
          ),
        ),
      ),
    );
  }
}
