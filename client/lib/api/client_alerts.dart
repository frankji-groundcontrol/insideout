part of 'client.dart';

/// What waits for the reader, and asking someone else.
mixin _AlertVerbs on _ApiCore {
  Future<Alerts> alerts() async => _parse(
    await _dio.get('/alerts'),
    (d) => Alerts.fromJson(d as Map<String, dynamic>),
  );

  /// Marks one alert as read; `late` stands for the late tasks, until
  /// tomorrow.
  Future<void> readAlert(String id, {int? eventRev}) async {
    await _parse(
      await _exec(req.postAlertRead(id, eventRev: eventRev)),
      (d) => d,
    );
  }

  /// Marks the specified visible alerts matching [kind] and `eventRev`.
  Future<({int applied, int skipped})> readAlertsBatch(
    String kind,
    List<({String id, int eventRev})> items,
  ) async {
    final res = await _exec(req.postAlertsReadBatch(kind, items));
    return _parse(res, (d) {
      final m = d as Map<String, dynamic>;
      return (
        applied: (m['applied'] as num?)?.toInt() ?? 0,
        skipped: (m['skipped'] as num?)?.toInt() ?? 0,
      );
    });
  }

  /// Answers a request for access with "not now".
  Future<void> refuseAccess(String id) async {
    await _parse(await _exec(req.postAccessRefuse(id)), (d) => d);
  }

  /// Puts a task before the person in charge of it.
  Future<void> askUrgently(String nodeId, String reason) async {
    await _parse(await _exec(req.postUrgent(nodeId, reason)), (d) => d);
  }

  Future<void> withdrawUrgent(String nodeId) async {
    await _parse(await _exec(req.deleteUrgent(nodeId)), (d) => d);
  }

  /// Asks whoever is in charge of a page to open it to the reader.
  Future<void> askAccess(PageKind kind, String id, String note) async {
    await _parse(await _exec(req.postAccessAsk(kind, id, note)), (d) => d);
  }
}
