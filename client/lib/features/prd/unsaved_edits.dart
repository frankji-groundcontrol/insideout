import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_modal.dart';
import 'close_tab_stub.dart' if (dart.library.ui_web) 'close_tab_web.dart';

typedef HasEdits = bool Function();

HasEdits? _open;
bool _asking = false;

/// While a PRD page is open, leaving it asks first when [hasEdits]. Closing the
/// browser tab asks in the browser's own words.
void watchEdits(HasEdits hasEdits) {
  _open = hasEdits;
  askOnClosingTab(hasEdits);
}

/// The page is gone. The next one may have come first and stays watched.
void unwatchEdits(HasEdits hasEdits) {
  if (_open != hasEdits) return;
  _open = null;
  askOnClosingTab(null);
}

/// Whether the open page may go: nothing is unsaved, or the person said so.
/// Signed out there is nothing left to save with.
Future<bool> mayLeaveEdits(BuildContext context) async {
  if (!(_open?.call() ?? false) || !context.read<Session>().isSignedIn) {
    return true;
  }
  if (_asking) return false;
  _asking = true;
  try {
    final t = context.read<Appearance>().t;
    return await showBlockConfirm(
      context: context,
      title: t('prd.leaveTitle'),
      message: t('prd.leaveMessage'),
      confirmText: t('prd.leave'),
      cancelText: t('prd.stay'),
      danger: true,
    );
  } finally {
    _asking = false;
  }
}
