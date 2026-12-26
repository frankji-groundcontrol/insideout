import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';

/// Asks for the current password and hands it to [onSubmit]. The dialog closes
/// only once that succeeds: it is busy meanwhile, and says why when it throws
/// ([errorText]). True after success, false for [cancelLabel], null when closed.
Future<bool?> askPassword({
  required BuildContext context,
  required String title,
  required Widget body,
  required String label,
  required String confirmLabel,
  required Future<void> Function(String password) onSubmit,
  required String Function(Object error) errorText,
  String? cancelLabel,
  bool danger = false,
  bool barrierDismissible = true,
}) async {
  final t = context.read<Appearance>().t;
  final navigator = Navigator.of(context, rootNavigator: true);
  final form = GlobalKey<_PasswordFormState>();
  final busy = ValueNotifier(false);
  // Closing the dialog does not stop a request under way: its result counts.
  Future<bool>? sending;
  Future<void> confirm() async {
    final state = form.currentState;
    if (state == null || busy.value || !state.validate()) return;
    busy.value = true;
    sending = state.send(onSubmit, errorText);
    final done = await sending!;
    busy.value = false;
    if (done && state.open) navigator.pop(true);
  }

  final answer = await showBlockModal<bool>(
    context: context,
    title: title,
    barrierDismissible: barrierDismissible,
    body: _PasswordForm(key: form, body: body, label: label, onDone: confirm),
    footer: [
      Flexible(
        child: BlockButton(
          label: cancelLabel ?? t('common.cancel'),
          variant: BlockButtonVariant.secondary,
          onPressed: () => navigator.pop(false),
        ),
      ),
      ValueListenableBuilder(
        valueListenable: busy,
        builder: (_, sending, _) => BlockButton(
          label: confirmLabel,
          variant: danger
              ? BlockButtonVariant.danger
              : BlockButtonVariant.primary,
          busy: sending,
          onPressed: sending ? null : confirm,
        ),
      ),
    ],
  );
  if (answer != true && sending != null && await sending!) return true;
  return answer;
}

class _PasswordForm extends StatefulWidget {
  const _PasswordForm({
    super.key,
    required this.body,
    required this.label,
    required this.onDone,
  });

  final Widget body;
  final String label;
  final VoidCallback onDone;

  @override
  State<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends State<_PasswordForm> {
  final _password = TextEditingController();
  bool _missing = false;
  String? _error;

  /// Whether the dialog is still the one on top.
  bool get open => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  bool validate() {
    setState(() => _missing = _password.text.isEmpty);
    return !_missing;
  }

  Future<bool> send(
    Future<void> Function(String) onSubmit,
    String Function(Object) errorText,
  ) async {
    setState(() => _error = null);
    try {
      await onSubmit(_password.text);
      return true;
    } on Object catch (e) {
      if (mounted) setState(() => _error = errorText(e));
      return false;
    }
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.body,
        const SizedBox(height: Cobalt.space4),
        BlockField(
          controller: _password,
          label: widget.label,
          obscure: true,
          autofocus: true,
          autofillHints: const [AutofillHints.password],
          revealLabel: t('login.showPassword'),
          hideLabel: t('login.hidePassword'),
          errorText: _missing ? t('common.fieldRequired') : null,
          onChanged: (_) {
            if (_missing) setState(() => _missing = false);
          },
          onSubmitted: (_) => widget.onDone(),
        ),
        if (_error != null) ...[
          const SizedBox(height: Cobalt.space4),
          Semantics(liveRegion: true, child: BlockBanner(message: _error!)),
        ],
      ],
    );
  }
}
