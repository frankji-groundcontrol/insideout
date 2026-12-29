import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/models.dart';
import 'session.dart';

/// Keeps the signed-in person's bookmarked roadmap nodes in sync across the
/// Dashboard, Roadmap header, and node cards.
class BookmarksController extends ChangeNotifier {
  BookmarksController(this._session) {
    _session.addListener(_onSession);
    _lifecycle = AppLifecycleListener(onResume: refresh);
    _onSession();
  }

  final Session _session;
  late final AppLifecycleListener _lifecycle;
  String? _userId;
  int _sessionSeq = 0;
  int _reqSeq = 0;
  bool _disposed = false;
  List<RoadmapBookmark> _items = const [];
  Set<String> _ids = const {};
  final Set<String> _pending = {};
  bool _loaded = false;
  bool _loading = false;
  Object? _error;

  List<RoadmapBookmark> get items => _items;
  bool get loaded => _loaded;
  bool get loading => _loading;
  Object? get error => _error;
  bool contains(String nodeId) => _ids.contains(nodeId);
  bool isPending(String nodeId) => _pending.contains(nodeId);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onSession() {
    final id = _session.user?.id;
    if (id == _userId) return;
    _userId = id;
    _sessionSeq++;
    _reqSeq++;
    _items = const [];
    _ids = const {};
    _pending.clear();
    _loaded = false;
    _loading = false;
    _error = null;
    scheduleMicrotask(_notify);
    if (id != null) refresh();
  }

  Future<void> refresh() async {
    final id = _userId;
    if (_disposed || id == null) return;
    final sSeq = _sessionSeq;
    final rSeq = ++_reqSeq;
    _loading = true;
    _error = null;
    _notify();
    try {
      final list = await _session.api.listBookmarks();
      if (_disposed || sSeq != _sessionSeq || rSeq != _reqSeq) return;
      _items = list;
      _ids = {for (final b in list) b.id};
      _loaded = true;
      _loading = false;
      _error = null;
      _notify();
    } on Object catch (e) {
      if (_disposed || sSeq != _sessionSeq || rSeq != _reqSeq) return;
      _loading = false;
      _error = e;
      _notify();
    }
  }

  /// Explicitly bookmarks [nodeId] using idempotent PUT.
  Future<void> add(String nodeId) => _mutate(nodeId, add: true);

  /// Explicitly removes [nodeId] from bookmarks using idempotent DELETE.
  Future<void> remove(String nodeId) => _mutate(nodeId, add: false);

  Future<void> _mutate(String nodeId, {required bool add}) async {
    final id = _userId;
    if (_disposed || id == null || _pending.contains(nodeId)) return;
    final sSeq = _sessionSeq;
    // Invalidate any in-flight GET so it cannot overwrite this newer write,
    // and clear its loading flag so a failed write never leaves loading stuck.
    _reqSeq++;
    _loading = false;
    _pending.add(nodeId);
    _notify();
    try {
      if (add) {
        await _session.api.addBookmark(nodeId);
      } else {
        await _session.api.removeBookmark(nodeId);
      }
      if (_disposed || sSeq != _sessionSeq) return;
      if (add) {
        _ids = {..._ids, nodeId};
      } else {
        _ids = {..._ids}..remove(nodeId);
        _items = _items.where((b) => b.id != nodeId).toList();
      }
      _loaded = true;
      _error = null;
      _notify();
      await refresh();
    } finally {
      if (!_disposed && sSeq == _sessionSeq) {
        _pending.remove(nodeId);
        _notify();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionSeq++;
    _lifecycle.dispose();
    _session.removeListener(_onSession);
    super.dispose();
  }
}
