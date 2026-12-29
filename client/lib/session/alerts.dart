import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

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

  /// Whether [now] was ever read for this person; else [error] says why not.
  bool get known => _readAt != null;
  Object? error;

  /// The urgent ones stand before the app, not only in the bar on top. Those
  /// that arrive during work wait in the bar.
  bool greeting = false;

  void _onSession() {
    final id = _session.user?.id;
    if (id == _userId) return;
    _userId = id;
    _timer?.cancel();
    now = const Alerts();
    _readAt = null;
    error = null;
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
      error = null;
      // Nothing urgent at the door: what comes later waits in the bar.
      if (read.loudCount == 0) greeting = false;
      notifyListeners();
    } on Object catch (e) {
      if (id != _userId) return;
      error = e;
      notifyListeners();
    } finally {
      _reading = false;
    }
  }

  /// Marks an alert as read (see [ApiClient.readAlert]); throws when it fails.
  Future<void> markRead(String id, {int? eventRev}) async {
    await _session.api.readAlert(id, eventRev: eventRev);
    await refresh();
  }

  /// Scoped CAS bulk mark-read for `direct` or `followed_update`, chunked at
  /// 100 items per HTTP request so large Direct lists never hit the 400 cap.
  Future<({int applied, int skipped})> markReadBatch(
    String kind,
    List<({String id, int eventRev})> items,
  ) async {
    const chunkSize = 100;
    var applied = 0;
    var skipped = 0;
    try {
      for (var i = 0; i < items.length; i += chunkSize) {
        final end = i + chunkSize < items.length ? i + chunkSize : items.length;
        final res = await _session.api.readAlertsBatch(
          kind,
          items.sublist(i, end),
        );
        applied += res.applied;
        skipped += res.skipped;
      }
      return (applied: applied, skipped: skipped);
    } finally {
      if (applied > 0 || items.isNotEmpty) {
        await refresh();
      }
    }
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

/// A page that reads itself again when what waits for the person changes, so
/// that it and the bell agree. While a dialog stands over the page it waits:
/// the page under a form that is being filled in stays as it is.
mixin FollowsAlerts<T extends StatefulWidget> on State<T> {
  /// Null for a page shown on its own, as in a test.
  AlertsController? _alerts;
  String? _seen;

  /// Reads the page again without taking away what it shows.
  Future<void> onAlerts();

  @override
  void initState() {
    super.initState();
    _alerts = context.read<AlertsController?>()?..addListener(_check);
    if (_alerts?.known ?? false) _seen = _alerts!.now.mark;
  }

  void _check() {
    if (!mounted || !_alerts!.known) return;
    final mark = _alerts!.now.mark;
    // The first read comes with the page's own.
    _seen ??= mark;
    if (mark == _seen || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _seen = mark;
    onAlerts();
  }

  @override
  void dispose() {
    _alerts?.removeListener(_check);
    super.dispose();
  }
}
