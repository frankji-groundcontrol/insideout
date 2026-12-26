import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/errors_l10n.dart';
import '../session/appearance.dart';
import 'block_button.dart';
import 'block_chrome.dart';
import 'block_field.dart';
import 'block_modal.dart';
import 'block_modal_close.dart';
import 'cobalt.dart';

/// One field spec for [showBlockForm].
class BlockFormField {
  const BlockFormField({
    required this.label,
    this.initial = '',
    this.multiline = false,
    this.required = false,
    this.maxLength,
  });

  final String label;
  final String initial;
  final bool multiline;
  final int? maxLength;

  /// Confirm refuses to close while this field is blank after trim: the
  /// write would fail server-side anyway, and a dialog that says so beats
  /// one that closes on a lost tap.
  final bool required;
}

/// Text prompt on the shared modal chrome (D2/D3): label-above raised fields,
/// sunken footer with cancel + confirm. Resolves to the field values, or null
/// on cancel/dismiss. A field marked [BlockFormField.required] keeps the
/// dialog open on confirm, saying why, until it is filled.
///
/// Give the write as [onSubmit]: the dialog then closes only once it succeeds.
/// While it runs the button is busy; when it throws, the dialog stays with
/// everything typed and says why ([errorText] words it, else the shared error
/// copy). The first field has the cursor, and Enter in the last single-line
/// field confirms.
Future<List<String>?> showBlockForm({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required List<BlockFormField> fields,
  Future<void> Function(List<String> values)? onSubmit,
  String? Function(Object error)? errorText,
}) async {
  final formKey = GlobalKey<_BlockFormState>();
  final t = context.read<Appearance>().t;
  final busy = ValueNotifier(false);
  // Closing the dialog does not stop a write under way: its result still counts.
  Future<List<String>?>? sending;
  Future<void> confirm() async {
    final form = formKey.currentState;
    if (form == null || busy.value || !form.validate()) return;
    final values = form.values;
    busy.value = true;
    sending = form.send(values, onSubmit, errorText);
    final sent = await sending;
    busy.value = false;
    if (sent != null && form.mounted) closeModal(form.context, sent);
  }

  final values = await showBlockModal<List<String>>(
    context: context,
    title: title,
    busy: () => busy.value,
    body: _BlockForm(key: formKey, fields: fields, onConfirm: confirm),
    footer: [
      ModalCloseButton(label: t('common.cancel')),
      ValueListenableBuilder(
        valueListenable: busy,
        builder: (_, sending, _) => BlockButton(
          label: confirmLabel,
          busy: sending,
          onPressed: sending
              ? null
              : () {
                  confirm();
                  formKey.currentState?.showMissing();
                },
        ),
      ),
    ],
  );
  return values ?? await sending;
}

class _BlockForm extends StatefulWidget {
  const _BlockForm({super.key, required this.fields, required this.onConfirm});

  final List<BlockFormField> fields;
  final VoidCallback onConfirm;

  @override
  State<_BlockForm> createState() => _BlockFormState();
}

class _BlockFormState extends State<_BlockForm> {
  late final List<TextEditingController> _controllers = [
    for (final field in widget.fields)
      TextEditingController(text: field.initial),
  ];

  late final List<bool> _missing = List.filled(widget.fields.length, false);

  late final List<FocusNode> _nodes = [
    for (final _ in widget.fields) FocusNode(),
  ];
  String? _error;

  /// Runs [write] on [values]; null, with the reason shown, when it fails.
  Future<List<String>?> send(
    List<String> values,
    Future<void> Function(List<String>)? write,
    String? Function(Object)? errorText,
  ) async {
    setState(() => _error = null);
    try {
      await write?.call(values);
      return values;
    } on Object catch (e) {
      if (mounted) {
        final t = context.read<Appearance>().t;
        setState(() => _error = errorText?.call(e) ?? localizedError(e, t));
      }
      return null;
    }
  }

  List<String> get values => [for (final c in _controllers) c.text];

  /// False, with each required field saying why, when one of them is blank
  /// after trim; the confirm button asks before it closes the dialog.
  bool validate() {
    var ok = true;
    for (var i = 0; i < widget.fields.length; i++) {
      _missing[i] =
          widget.fields[i].required && _controllers[i].text.trim().isEmpty;
      if (_missing[i]) ok = false;
    }
    setState(() {});
    return ok;
  }

  /// Puts the cursor where text is missing, after a press on the button; after
  /// Enter the field takes it back itself.
  void showMissing() {
    final first = _missing.indexOf(true);
    if (first >= 0) _nodes[first].requestFocus();
  }

  void _typed(int i) {
    if (!_missing[i]) return;
    setState(() => _missing[i] = false);
  }

  @override
  void dispose() {
    for (final n in _nodes) {
      n.dispose();
    }
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < widget.fields.length; i++) ...[
          if (i > 0) const SizedBox(height: Cobalt.space4),
          if (widget.fields[i].multiline)
            BlockTextarea(
              label: widget.fields[i].label,
              controller: _controllers[i],
              focusNode: _nodes[i],
              maxLength: widget.fields[i].maxLength,
              errorText: _missing[i] ? t('common.fieldRequired') : null,
              onChanged: (_) => _typed(i),
            )
          else
            BlockField(
              label: widget.fields[i].label,
              controller: _controllers[i],
              focusNode: _nodes[i],
              maxLength: widget.fields[i].maxLength,
              errorText: _missing[i] ? t('common.fieldRequired') : null,
              onChanged: (_) => _typed(i),
              textInputAction: i == widget.fields.length - 1
                  ? TextInputAction.done
                  : TextInputAction.next,
              onSubmitted: i == widget.fields.length - 1
                  ? (_) => widget.onConfirm()
                  : null,
            ),
        ],
        if (_error != null) ...[
          const SizedBox(height: Cobalt.space4),
          Semantics(liveRegion: true, child: BlockBanner(message: _error!)),
        ],
      ],
    );
  }
}
