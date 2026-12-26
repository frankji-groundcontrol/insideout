import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../session/session.dart';
import 'auth_form_errors.dart';
import 'password_dialog.dart';

/// Shows the sign-in dialog over whatever page is open each time the server
/// ends the [session], so nothing typed on that page is lost. Closed, it comes
/// back with the next refused request; a hidden page has nothing to close it for.
void askWhenSessionEnds(Session session, GlobalKey<NavigatorState> navigator) {
  var open = false;
  session.addListener(() async {
    if (open) return;
    open = true;
    try {
      do {
        final context = navigator.currentContext;
        if (!session.ended || context == null) return;
        await _ask(context, session);
      } while (session.endedElsewhere);
    } finally {
      open = false;
    }
  });
}

Future<void> _ask(BuildContext context, Session session) async {
  final t = context.read<Appearance>().t;
  final again = await askPassword(
    context: context,
    title: t('session.endedTitle'),
    body: Text(t('session.endedBody', {'email': session.user!.email})),
    label: t('login.password'),
    confirmLabel: t('login.loginButton'),
    cancelLabel: t('session.endedLeave'),
    barrierDismissible: false,
    onSubmit: session.signInAgain,
    errorText: (e) => signInError(e, t, refused: 'profile.deleteWrongPassword'),
  );
  if (again == false) await session.clear();
}
