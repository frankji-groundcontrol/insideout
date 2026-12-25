class ApiException implements Exception {
  ApiException(
    this.message, {
    this.status,
    this.code,
    this.retryAfterSeconds,
    this.liveCount,
    this.evidenceCount,
    this.doneCount,
    this.validatedCount,
    this.problems = const {},
  });

  final String message;
  final int? status;
  final String? code;
  final int? retryAfterSeconds;
  final int? liveCount;

  /// What a roadmap replace would erase (409 replace_conflict and
  /// roadmap_replace_has_history).
  final int? evidenceCount;
  final int? doneCount;
  final int? validatedCount;

  /// The code of each change a list was refused for, by its place from 0
  /// (409 changes_refused).
  final Map<int, String> problems;

  @override
  String toString() => message;
}

ApiException toApiError(int? status, Map<String, dynamic> body) {
  final code = body['code'] as String?;
  final message = (body['error'] as String?) ?? 'Request failed';
  final retry = body['retryAfterSeconds'];
  int? retryAfter;
  if (retry is num) retryAfter = retry.toInt();
  int? count(String key) {
    final v = body[key];
    return v is num ? v.toInt() : null;
  }

  return ApiException(
    message,
    status: status,
    code: code,
    retryAfterSeconds: retryAfter,
    liveCount: count('liveCount'),
    evidenceCount: count('evidenceCount'),
    doneCount: count('doneCount'),
    validatedCount: count('validatedCount'),
    problems: {
      for (final p in (body['problems'] as List?) ?? const [])
        if (p case {'change': final int at, 'code': final String code})
          at: code,
    },
  );
}

/// Codes that put a Coach send on backoff (countdown, composer locked).
bool isCoachBackoff(ApiException e) {
  return e.code == 'app_throttle' ||
      e.code == 'circuit_open' ||
      e.code == 'anthropic_rate_limit';
}

/// A Coach backoff because the AI service is down or saturated (circuit open,
/// queue busy), not because the caller was rate limited. Read from the code,
/// never from the English message.
bool isCoachUnavailable(ApiException e) => e.code == 'circuit_open';

int coachRetrySeconds(ApiException e) {
  if (e.retryAfterSeconds != null) return e.retryAfterSeconds!;
  return e.code == 'app_throttle' ? 60 : 30;
}

/// The words for a Coach backoff with [seconds] left. A wait of more than an
/// hour is the server's daily limit, so it is told in hours.
String coachBackoffMessage(
  Object? e,
  int seconds,
  String Function(String key, [Map<String, Object> params]) t,
) {
  if (e is ApiException && isCoachUnavailable(e)) {
    return t('coach.serviceUnavailable', {'seconds': seconds});
  }
  if (seconds > 3600) {
    return t('coach.dailyLimit', {'hours': (seconds / 3600).ceil()});
  }
  return t('coach.rateLimited', {'seconds': seconds});
}
