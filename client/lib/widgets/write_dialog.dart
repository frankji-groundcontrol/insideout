import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../api/errors_l10n.dart';
import '../session/appearance.dart';
import '../theme/block_button.dart';
import '../theme/block_chrome.dart';
import '../theme/block_modal.dart';
import '../theme/cobalt.dart';

/// A dialog around one write, for a [body] that `showBlockForm` cannot hold.
/// It closes only once the write succeeds: while it runs the button is busy,
/// and when it throws the dialog stays, with everything typed, and says why.
/// A write that answers false sent nothing: a field in [body] says what is
/// missing. [other] is a second write, such as removing what is edited.
///
/// True when something was written, also when the dialog was closed meanwhile.
Future<bool> showWriteDialog({
  required BuildContext context,
  required String title,
  required String confirmLabel,
  required Widget body,
  required Future<bool> Function()? write,
  ({String label, Future<bool> Function() write})? other,
}) async {
  final t = context.read<Appearance>().t;
  final navigator = Navigator.of(context, rootNavigator: true);
  final state = ValueNotifier<({bool busy, Object? error})>((
    busy: false,
    error: null,
  ));
  final bodyKey = GlobalKey();
  Future<bool>? sending;

  Future<bool> send(Future<bool> Function() write) async {
    state.value = (busy: true, error: null);
    try {
      final sent = await write();
      state.value = (busy: false, error: null);
      final inside = bodyKey.currentContext;
      if (sent && inside != null && inside.mounted) {
        if (ModalRoute.of(inside)?.isCurrent ?? false) navigator.pop();
      }
      return sent;
    } on Object catch (e) {
      state.value = (busy: false, error: e);
      return false;
    }
  }

  void press(Future<bool> Function() write) {
    if (!state.value.busy) sending = send(write);
  }

  await showBlockModal<void>(
    context: context,
    title: title,
    body: ValueListenableBuilder(
      key: bodyKey,
      valueListenable: state,
      child: body,
      builder: (_, now, body) =>
          _Body(busy: now.busy, error: now.error, child: body!),
    ),
    footer: [
      if (other != null)
        ValueListenableBuilder(
          valueListenable: state,
          builder: (_, now, _) => BlockButton(
            label: other.label,
            variant: BlockButtonVariant.secondary,
            onPressed: now.busy ? null : () => press(other.write),
          ),
        ),
      BlockButton(
        label: t('common.cancel'),
        variant: BlockButtonVariant.secondary,
        onPressed: () => navigator.pop(),
      ),
      if (write != null)
        ValueListenableBuilder(
          valueListenable: state,
          builder: (_, now, _) => BlockButton(
            label: confirmLabel,
            busy: now.busy,
            onPressed: now.busy ? null : () => press(write),
          ),
        ),
    ],
  );
  return await sending ?? false;
}

class _Body extends StatelessWidget {
  const _Body({required this.busy, required this.error, required this.child});

  final bool busy;
  final Object? error;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AbsorbPointer(absorbing: busy, child: child),
      if (error case final error?) ...[
        const SizedBox(height: Cobalt.space4),
        Semantics(
          liveRegion: true,
          child: BlockBanner(
            message: localizedError(error, context.watch<Appearance>().t),
          ),
        ),
      ],
    ],
  );
}
