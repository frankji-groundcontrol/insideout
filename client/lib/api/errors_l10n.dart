import 'dart:async';

import 'package:dio/dio.dart';

import 'errors.dart';
import 'requests.dart' show idempotencyHeader;

/// USER-11 (review 2): the UI is zh-CN-first, but every FutureBuilder
/// error branch rendered the raw English server text as page content.
/// One mapper, routed through all data-page error branches: ApiException
/// maps by status (with the coach-backoff codes collapsed to one string and
/// the repo-link codes mapped by code), transport failures map to "network",
/// everything else to a generic apology. Auth forms deliberately do NOT use
/// this — a login 401 means "wrong credentials", not "session expired", and
/// deserves its own copy.
typedef TFn = String Function(String key, [Map<String, Object?>? args]);

/// Codes whose advice the status cannot give (rv4-FR-F03, F09, F16): a repo
/// GitHub does not show the server needs the App installed, a repo another
/// project holds is not fixed by a refresh, and a stored link that is no
/// GitHub address must be linked again. Checked before the status.
const _codeKeys = <String, String>{
  'github_repo_not_visible': 'error.githubRepoNotVisible',
  'github_repo_url_invalid': 'error.githubRepoUrlInvalid',
  'github_not_found': 'error.githubRepoNotFound',
  'github_no_repo': 'error.githubNoRepo',
  'github_repo_already_linked': 'error.githubRepoAlreadyLinked',
  // A 409 that a refresh cannot fix: the PRD needs an admin's approval.
  'prd_not_approved': 'error.prdNotApproved',
  // A 429 that waiting does not fix.
  'too_many_steps': 'error.coachTooManySteps',
  'coach_offline': 'error.coachOffline',
  'message_too_long': 'error.messageTooLong',
  'conversation_busy': 'error.conversationBusy',
  'conversation_ended': 'error.conversationEnded',
  'conversation_full': 'error.conversationFull',
  'section_changed': 'error.sectionChanged',
  'section_too_long': 'error.sectionTooLong',
  'content_refusal': 'error.contentRefusal',
  'upstream_stall': 'error.upstreamStall',
  // About a picture for the coach. "too many" is this app's own.
  'picture_unreadable': 'error.pictureUnreadable',
  'picture_too_big': 'error.pictureTooBig',
  'picture_quota': 'error.pictureQuota',
  'picture_gone': 'error.pictureGone',
  'picture_too_many': 'error.pictureTooMany',
  'request_running': 'error.requestRunning',
  'invalid_transition': 'error.invalidTransition',
  'prd_changed': 'error.prdChanged',
  // A refused dependency link: the reason, since a refresh fixes nothing.
  'dependency_self': 'error.dependencySelf',
  'dependency_cycle': 'error.dependencyCycle',
  'dependency_in_tree': 'error.dependencyInTree',
  'deadline_suggest': 'error.deadlineSuggest',
  'deadline_reason': 'error.deadlineReason',
  'node_changed': 'error.nodeChanged',
  'deadline_changed': 'error.deadlineChanged',
  'urgent_own': 'error.urgentOwn',
  'urgent_open': 'error.urgentOpen',
  'urgent_finished': 'error.urgentFinished',
  // A 429 that a few seconds do not fix.
  'urgent_limit': 'error.urgentLimit',
  'restricted_tasks': 'error.restrictedTasks',
  // A refused list of changes to the plan; the list marks which.
  'changes_refused': 'error.changesRefused',
  'changes_decided': 'error.changesDecided',
  'changes_not_undoable': 'error.changesNotUndoable',
  'change_stale': 'error.changeStale',
  'change_ref': 'error.changeRef',
  'change_nothing': 'error.changeNothing',
  'change_holds': 'error.changeHolds',
};

/// The first failure of several reads awaited at once with `(a, b).wait`.
Object _first(ParallelWaitError<Object?, Object?> error) {
  final all = switch (error.errors) {
    final List<AsyncError?> all => all,
    (final AsyncError? a, final AsyncError? b) => [a, b],
    (final AsyncError? a, final AsyncError? b, final AsyncError? c) => [
      a,
      b,
      c,
    ],
    _ => const <AsyncError?>[],
  };
  return all.nonNulls.firstOrNull?.error ?? error.toString();
}

/// A write that got no answer in time. It may have reached the server, so it
/// has not failed: without an [idempotencyHeader] a second try can do it twice.
bool _unanswered(Object error) =>
    error is DioException &&
    error.requestOptions.method != 'GET' &&
    const {
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    }.contains(error.type);

/// What to say after a write that threw: [failedKey] with the reason, or only
/// that there was no answer.
String writeError(Object error, TFn t, {String failedKey = 'write.failed'}) {
  final why = localizedError(error, t);
  return _unanswered(error) ? why : t(failedKey, {'error': why});
}

String localizedError(Object error, TFn t) {
  if (error is ParallelWaitError) return localizedError(_first(error), t);
  if (error is ApiException) {
    final byCode = _codeKeys[error.code];
    if (byCode != null) return t(byCode);
    final wait = error.retryAfterSeconds;
    if (!isCoachBackoff(error) && error.status == 429 && wait != null) {
      return t('error.throttledFor', {'n': (wait / 60).ceil()});
    }
    if (isCoachBackoff(error) || error.status == 429) {
      return t('error.throttled');
    }
    switch (error.status) {
      case 400:
        return t('error.badRequest');
      case 401:
        return t('error.unauthorized');
      case 403:
        return t('error.forbidden');
      case 404:
        return t('error.notFound');
      case 409:
        return t('error.conflict');
    }
    if (error.status != null && error.status! >= 500) {
      return t('error.server');
    }
    return t('error.generic');
  }
  // validateStatus (<500) makes dio throw for every 5xx, so a server fault
  // reaches here as a DioException; it must not read as a dead connection.
  if (error is DioException && (error.response?.statusCode ?? 0) >= 500) {
    return t('error.server');
  }
  if (_unanswered(error)) {
    final once = (error as DioException).requestOptions.headers.containsKey(
      idempotencyHeader,
    );
    return t(once ? 'error.noAnswerOnce' : 'error.noAnswer');
  }
  if (error is DioException || error is TimeoutException) {
    return t('error.network');
  }
  return t('error.generic');
}
