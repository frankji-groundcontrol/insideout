import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/models.dart';
import 'session.dart';

/// Keeps the signed-in person's bookmarked roadmap nodes in sync across the
/// Dashboard, Roadmap header, and node cards using an authoritative snapshot
/// plus a per-node optimistic overlay so concurrent writes never clobber or
/// roll back each other, and trailing refreshes are never lost.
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
  bool _inFlight = false;
  bool _trailing = false;
  bool _needsReconcile = false;

  // Authoritative server snapshot.
  List<RoadmapBookmark> _baseItems = const [];
  Set<String> _baseIds = const {};
  final Map<String, BookmarkNotifyMode> _baseModes = {};

  // Per-node optimistic overlay & intent tokens.
  final Set<String> _pending = {};
  final Set<String> _optimisticAdded = {};
  final Set<String> _optimisticRemoved = {};
  final Map<String, BookmarkNotifyMode> _optimisticModes = {};
  final Map<String, int> _intentSeq = {};

  bool _loaded = false;
  bool _loading = false;
  Object? _error;

  int get sessionSeq => _sessionSeq;
  int intentOf(String nodeId) => _intentSeq[nodeId] ?? 0;

  List<RoadmapBookmark> get items {
    if (_optimisticRemoved.isEmpty && _optimisticModes.isEmpty) {
      return _baseItems;
    }
    return [
      for (final b in _baseItems)
        if (!_optimisticRemoved.contains(b.id))
          _optimisticModes.containsKey(b.id)
              ? b.copyWith(notifyMode: _optimisticModes[b.id]!)
              : b,
    ];
  }

  bool get loaded => _loaded;
  bool get loading => _loading;
  Object? get error => _error;

  bool contains(String nodeId) {
    if (_optimisticRemoved.contains(nodeId)) return false;
    if (_optimisticAdded.contains(nodeId)) return true;
    return _baseIds.contains(nodeId);
  }

  bool isPending(String nodeId) => _pending.contains(nodeId);

  BookmarkNotifyMode modeOf(String nodeId) =>
      _optimisticModes[nodeId] ??
      _baseModes[nodeId] ??
      BookmarkNotifyMode.subtree;

  RoadmapBookmark? find(String nodeId) {
    if (_optimisticRemoved.contains(nodeId)) return null;
    for (final b in _baseItems) {
      if (b.id == nodeId) {
        final mode = _optimisticModes[nodeId];
        return mode == null ? b : b.copyWith(notifyMode: mode);
      }
    }
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _onSession() {
    final id = _session.user?.id;
    if (id == _userId) return;
    _userId = id;
    _sessionSeq++;
    _reqSeq++;
    _inFlight = false;
    _trailing = false;
    _needsReconcile = false;
    _baseItems = const [];
    _baseIds = const {};
    _baseModes.clear();
    _pending.clear();
    _optimisticAdded.clear();
    _optimisticRemoved.clear();
    _optimisticModes.clear();
    _intentSeq.clear();
    _loaded = false;
    _loading = false;
    _error = null;
    scheduleMicrotask(_notify);
    if (id != null) refresh();
  }

  /// Coalesced refresh: at most one in-flight request plus one trailing reload.
  /// Never discards an active per-node optimistic overlay.
  Future<void> refresh() async {
    final id = _userId;
    if (_disposed || id == null) return;
    if (_inFlight) {
      _trailing = true;
      return;
    }
    _inFlight = true;
    final sSeq = _sessionSeq;
    final rSeq = ++_reqSeq;
    _loading = true;
    _error = null;
    _notify();
    try {
      final list = await _session.api.listBookmarks();
      if (_disposed || sSeq != _sessionSeq || rSeq != _reqSeq) return;
      _baseItems = list;
      _baseIds = {for (final b in list) b.id};
      _baseModes
        ..clear()
        ..addEntries(list.map((b) => MapEntry(b.id, b.notifyMode)));
      _needsReconcile = false;
      _loaded = true;
      _loading = false;
      _error = null;
      _notify();
    } on Object catch (e) {
      if (_disposed || sSeq != _sessionSeq || rSeq != _reqSeq) return;
      _loading = false;
      _error = e;
      _notify();
    } finally {
      if (!_disposed && sSeq == _sessionSeq) {
        _inFlight = false;
        if (_trailing) {
          _trailing = false;
          unawaited(refresh());
        }
      }
    }
  }

  /// Bookmarks [nodeId]. Optional [notifyMode] sets or updates alert scope.
  Future<void> add(String nodeId, {BookmarkNotifyMode? notifyMode}) =>
      _mutate(nodeId, add: true, notifyMode: notifyMode);

  /// Re-adds [nodeId] only if the session and node intent have not moved since
  /// the removal that offered Undo.
  Future<bool> undoRemove(
    String nodeId, {
    required int sessionSeq,
    required int expectedIntent,
    BookmarkNotifyMode? notifyMode,
  }) async {
    if (_disposed ||
        sessionSeq != _sessionSeq ||
        intentOf(nodeId) != expectedIntent) {
      return false;
    }
    await add(nodeId, notifyMode: notifyMode);
    return true;
  }

  /// Updates alert scope ONLY on an existing bookmark (never recreates).
  /// Optional [noticeId]/[eventRev] pin alert-originated mutes against stale
  /// or recreated subscriptions (409 notice_changed).
  Future<void> setNotifyMode(
    String nodeId,
    BookmarkNotifyMode mode, {
    String? noticeId,
    int? eventRev,
  }) async {
    final id = _userId;
    if (_disposed || id == null || _pending.contains(nodeId)) return;
    final sSeq = _sessionSeq;
    _intentSeq[nodeId] = intentOf(nodeId) + 1;
    // Invalidate pre-mutation GETs; also invalidate again on success before
    // dropping the overlay so an SSE GET started mid-write cannot revert mode.
    _reqSeq++;
    _trailing = false;
    _loading = false;
    _pending.add(nodeId);
    _optimisticModes[nodeId] = mode;
    _notify();
    try {
      await _session.api.setBookmarkNotifyMode(
        nodeId,
        bookmarkNotifyModeKey(mode),
        noticeId: noticeId,
        eventRev: eventRev,
      );
      if (_disposed || sSeq != _sessionSeq) return;
      _reqSeq++;
      _loading = false;
      _baseModes[nodeId] = mode;
      _baseItems = [
        for (final b in _baseItems)
          if (b.id == nodeId) b.copyWith(notifyMode: mode) else b,
      ];
      _optimisticModes.remove(nodeId);
      _needsReconcile = true;
      if (_inFlight) {
        _trailing = true;
      } else {
        unawaited(refresh());
      }
    } on Object {
      if (!_disposed && sSeq == _sessionSeq) {
        _optimisticModes.remove(nodeId);
        if (_needsReconcile) {
          if (_inFlight) {
            _trailing = true;
          } else {
            unawaited(refresh());
          }
        }
      }
      rethrow;
    } finally {
      if (!_disposed && sSeq == _sessionSeq) {
        _pending.remove(nodeId);
        _notify();
      }
    }
  }

  /// Removes [nodeId] from bookmarks with optimistic per-node overlay.
  Future<void> remove(String nodeId) => _mutate(nodeId, add: false);

  Future<void> _mutate(
    String nodeId, {
    required bool add,
    BookmarkNotifyMode? notifyMode,
  }) async {
    final id = _userId;
    if (_disposed || id == null || _pending.contains(nodeId)) return;
    final sSeq = _sessionSeq;
    _intentSeq[nodeId] = intentOf(nodeId) + 1;
    // Invalidate any pre-mutation GET so stale responses cannot resurrect a
    // removed bookmark; a fresh GET runs once the write succeeds.
    _reqSeq++;
    _trailing = false;
    _loading = false;
    _pending.add(nodeId);
    if (add) {
      _optimisticRemoved.remove(nodeId);
      _optimisticAdded.add(nodeId);
      if (notifyMode != null) _optimisticModes[nodeId] = notifyMode;
    } else {
      _optimisticAdded.remove(nodeId);
      _optimisticModes.remove(nodeId);
      _optimisticRemoved.add(nodeId);
    }
    _notify();
    try {
      if (add) {
        await _session.api.addBookmark(
          nodeId,
          notifyMode: notifyMode == null
              ? null
              : bookmarkNotifyModeKey(notifyMode),
        );
      } else {
        await _session.api.removeBookmark(nodeId);
      }
      if (_disposed || sSeq != _sessionSeq) return;
      // Invalidate any SSE-triggered GET that started while the write was in
      // flight so it cannot resurrect a deleted row after the overlay drops.
      _reqSeq++;
      _loading = false;
      if (add) {
        _baseIds = {..._baseIds, nodeId};
        if (notifyMode != null) _baseModes[nodeId] = notifyMode;
        _optimisticAdded.remove(nodeId);
        _optimisticModes.remove(nodeId);
      } else {
        _baseIds = {..._baseIds}..remove(nodeId);
        _baseModes.remove(nodeId);
        _baseItems = _baseItems.where((b) => b.id != nodeId).toList();
        _optimisticRemoved.remove(nodeId);
      }
      _loaded = true;
      _error = null;
      _needsReconcile = true;
      _notify();
      if (_inFlight) {
        _trailing = true;
      } else {
        unawaited(refresh());
      }
    } on Object {
      if (!_disposed && sSeq == _sessionSeq) {
        if (add) {
          _optimisticAdded.remove(nodeId);
          _optimisticModes.remove(nodeId);
        } else {
          _optimisticRemoved.remove(nodeId);
        }
        if (_needsReconcile) {
          if (_inFlight) {
            _trailing = true;
          } else {
            unawaited(refresh());
          }
        }
      }
      rethrow;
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
