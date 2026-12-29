part of 'alerts_page.dart';

/// Direct and Following section builders split from alerts_page.dart to stay
/// comfortably within the 350-line file budget.
extension _AlertsSections on _AlertsPageState {
  List<Widget> _directSection(List<Notice> direct, TFn t) => [
    alertSectionHeading(context, t('alerts.direct')),
    if (direct.any((n) => !n.read)) ...[
      _btn(
        'batch:direct',
        t('alerts.markAllRead'),
        () => _markBatch('direct', direct),
      ),
      const SizedBox(height: Cobalt.space2),
    ],
    for (final n in direct)
      AlertRow(
        notice: n,
        body: formatNoticeBody(n, t),
        onTap: () => _open(n),
        action: n.kind == 'access_asked' && n.page != null
            ? Wrap(
                spacing: Cobalt.space2,
                runSpacing: Cobalt.space2,
                children: [
                  _btn(
                    n.id,
                    t('alerts.letView'),
                    () => _writeKey(
                      n.id,
                      (s) => s.api.sharePage(
                        n.page!,
                        n.pageId,
                        n.fromId,
                        (level: 'view', below: true),
                        noticeId: n.id,
                      ),
                    ),
                  ),
                  _btn(
                    n.id,
                    t('alerts.notNow'),
                    () => _writeKey(
                      n.id,
                      (s) => s.api.refuseAccess(n.id),
                    ),
                  ),
                ],
              )
            : null,
      ),
  ];

  List<Widget> _followedSection(List<Notice> followed, int hidden, TFn t) => [
    alertSectionHeading(context, t('alerts.following')),
    if (hidden > 0) ...[
      BlockBanner(message: t('alerts.hiddenUnread', {'n': hidden})),
      const SizedBox(height: Cobalt.space2),
    ],
    if (followed.any((n) => !n.read)) ...[
      _btn(
        'batch:followed_update',
        t('alerts.markAllRead'),
        () => _markBatch('followed_update', followed),
      ),
      const SizedBox(height: Cobalt.space2),
    ],
    for (final n in followed)
      AlertRow(
        notice: n,
        body: formatNoticeBody(n, t),
        via: n.eventDetail?.viaTitle,
        onTap: () => _open(n),
        action: Wrap(
          spacing: Cobalt.space2,
          runSpacing: Cobalt.space2,
          children: [
            if (n.projectId.isNotEmpty && n.pageId.isNotEmpty)
              _btn(
                'open:${n.id}',
                t('alerts.openInRoadmap'),
                () => _open(
                  n,
                  navigateTo: '/projects/${n.projectId}/roadmap/${n.pageId}',
                ),
              ),
            if (n.eventDetail?.viaNodeId case final viaId?)
              _btn(
                'unfollow:$viaId',
                t('alerts.unfollow'),
                () => _unfollow(viaId, noticeId: n.id, eventRev: n.eventRev),
              ),
          ],
        ),
      ),
  ];
}
