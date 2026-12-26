import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/models.dart';
import 'session.dart';

/// Keeps what waits for the signed-in person: read when they sign in or
/// reopen the app, then every few seconds while the app is in view. Asked for,
/// not pushed: a live connection in each tab would use up the six that a
/// browser allows on plain HTTP (BUG-031).
class AlertsController extends ChangeNotifier {
  AlertsController(this._session) {
    _session.addListener(_onSession);
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    _onSession();
  }

  static const _every = Duration(seconds: 10);

  /// Coming back after this long counts as opening the app again.
  static const _away = Duration(minutes: 30);

  final Session _session;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  String? _userId;
  DateTime? _readAt;
  bool _reading = false;

  Alerts now = const Alerts();

  /// The urgent ones stand before the app, not only in the bar on top. Those
  /// that arrive during work wait in the bar.
  bool greeting = false;

  void _onSession() {
    final id = _session.user?.id;
    if (id == _userId) return;
    _userId = id;
    _timer?.cancel();
    now = const Alerts();
    greeting = id != null;
    // A session change can arrive while widgets build.
    scheduleMicrotask(notifyListeners);
    if (id == null) return;
    _timer = Timer.periodic(_every, (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != null && state != AppLifecycleState.resumed) return;
      // A slow server is not asked again before it has answered.
      if (!_reading) refresh();
    });
    refresh();
  }

  void _onResume() {
    final last = _readAt;
    if (last != null && DateTime.now().difference(last) > _away) {
      greeting = true;
    }
    refresh();
  }

  /// Reads again. A failed read keeps what is known; the next one makes up
  /// for it.
  Future<void> refresh() async {
    final id = _userId;
    if (id == null) return;
    _reading = true;
    try {
      final read = await _session.api.alerts();
      if (id != _userId) return;
      now = read;
      _readAt = DateTime.now();
      // Nothing urgent at the door: what comes later waits in the bar.
      if (read.loudCount == 0) greeting = false;
      notifyListeners();
    } on Object {
      return;
    } finally {
      _reading = false;
    }
  }

  /// Marks an alert as read (see [ApiClient.readAlert]); throws when it fails.
  Future<void> markRead(String id) async {
    await _session.api.readAlert(id);
    await refresh();
  }

  /// Puts the urgent ones before the app, or back into the bar.
  void greet(bool on) {
    greeting = on;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    _session.removeListener(_onSession);
    super.dispose();
  }
}
