part of 'roadmap_controller.dart';

/// The live half: what the progress and the presence stream bring.
extension _RoadmapLive on RoadmapController {
  Future<void> _progressLoop() => _retrying(
    () => _api.progressStream(projectId, (p) {
      if (!_live) return;
      // The reading is project-wide: an opened tree reads its own.
      if (rootId == null) liveProgress = p;
      changes.value++;
      _changed();
      if (_heard) {
        // Several changes in a row are one reading.
        _soon ??= Timer(const Duration(milliseconds: 300), () {
          _soon = null;
          refresh();
        });
      }
      _heard = true;
    }, stop: _sessionStop),
  );

  Future<void> _presenceLoop() => _retrying(
    () => _api.presenceStream(
      projectId,
      _clientId,
      (entries) {
        final live = entries.map((e) => e.sessionId).toSet();
        cursors.removeWhere((id, _) => !live.contains(id));
        presence = entries;
        _changed();
      },
      onCursor: (sessionId, name, x, y) {
        cursors[sessionId] = CursorDot(
          sessionId: sessionId,
          name: name,
          x: x,
          y: y,
        );
        _changed();
      },
      stop: _sessionStop,
    ),
  );
}
