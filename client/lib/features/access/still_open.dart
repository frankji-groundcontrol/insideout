import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/errors.dart';
import '../../session/session.dart';

/// A page that notices when it is taken away from the reader, or deleted, while
/// it stands open: it asks every half minute, and when they come back to the
/// tab. It asks nothing in a hidden tab. The roadmap learns it from its live
/// stream; one more stream in every tab would use up the few connections a
/// browser allows (BUG-031).
mixin StillOpen<T extends StatefulWidget> on State<T> {
  static const _every = Duration(seconds: 30);

  Timer? _timer;
  AppLifecycleListener? _focus;
  var _asking = false;

  /// Whether the page is shown, so that there is something to lose.
  bool get isOpen;

  /// Reads the page: false, or "not found", when it is closed to the reader.
  Future<bool> stillOpen(ApiClient api);

  /// Shows the closed page; [error] is the server's "not found", if it said so.
  void onClosed(ApiException? error);

  @override
  void initState() {
    super.initState();
    _focus = AppLifecycleListener(onResume: askStillOpen);
    _timer = Timer.periodic(_every, (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null ||
          state == AppLifecycleState.resumed ||
          state == AppLifecycleState.inactive) {
        askStillOpen();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus?.dispose();
    super.dispose();
  }

  /// Asks now. A page under a dialog waits, as with the bell (FollowsAlerts). A read that fails says
  /// nothing about access; the next one makes up for it.
  Future<void> askStillOpen() async {
    if (_asking || !isOpen || !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    _asking = true;
    ApiException? closed;
    try {
      if (await stillOpen(context.read<Session>().api)) return;
    } on ApiException catch (e) {
      if (e.status != 404) return;
      closed = e;
    } on Exception {
      return;
    } finally {
      _asking = false;
    }
    if (mounted && isOpen) onClosed(closed);
  }
}
