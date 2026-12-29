import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/bookmarks.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import '../deadlines/deadline_answers.dart';
import '../deadlines/show_task.dart';
import 'alert_row.dart';
import 'alerts_detail_text.dart';

part 'alerts_sections.dart';

/// The bell: urgent requests, dates awaiting answer, Direct messages, and
/// Following updates (with CAS-safe scoped bulk read and inline Unfollow).
class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key, this.taskId});

  final String? taskId;

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  final Set<String> _pending = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _alerts.refresh();
      _showTask();
    });
  }

  @override
  void didUpdateWidget(AlertsPage old) {
    super.didUpdateWidget(old);
    if (widget.taskId == old.taskId) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showTask();
    });
  }

  Future<void> _showTask() async {
    final id = widget.taskId;
    if (id == null) return;
    final left = await showTask(context, id);
    if (!left && mounted && widget.taskId == id) {
      Router.neglect(context, () => context.go('/alerts'));
    }
  }

  AlertsController get _alerts => context.read<AlertsController>();

  Future<void> _writeKey(
    String key,
    Future<void> Function(Session s) write,
  ) async {
    if (_pending.contains(key)) return;
    final session = context.read<Session>();
    setState(() => _pending.add(key));
    try {
      if (await guardWrite(context, () => write(session)) && mounted) {
        await _alerts.refresh();
      }
    } finally {
      if (mounted) setState(() => _pending.remove(key));
    }
  }

  Future<void> _markBatch(String kind, List<Notice> list) async {
    final unread = [
      for (final n in list)
        if (!n.read) (id: n.id, eventRev: n.eventRev),
    ];
    if (unread.isEmpty || _pending.contains('batch:$kind')) return;
    final t = context.read<Appearance>().t;
    final bookmarks = context.read<BookmarksController?>();
    setState(() => _pending.add('batch:$kind'));
    try {
      final res = await _alerts.markReadBatch(kind, unread);
      if (kind == 'followed_update') {
        await bookmarks?.refresh();
      }
      if (mounted && res.skipped > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('alerts.followed_update.partialRead'))),
        );
      }
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(localizedError(e, t))));
      }
    } finally {
      if (mounted) setState(() => _pending.remove('batch:$kind'));
    }
  }

  Future<void> _unfollow(
    String viaNodeId, {
    String? noticeId,
    int? eventRev,
  }) async {
    final bookmarks = context.read<BookmarksController?>();
    if (bookmarks == null ||
        bookmarks.isPending(viaNodeId) ||
        _pending.contains('unfollow:$viaNodeId')) {
      return;
    }
    final t = context.read<Appearance>().t;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _pending.add('unfollow:$viaNodeId'));
    try {
      final ok = await guardWrite(
        context,
        () => bookmarks.setNotifyMode(
          viaNodeId,
          BookmarkNotifyMode.none,
          noticeId: noticeId,
          eventRev: eventRev,
        ),
      );
      if (mounted) {
        if (ok) {
          messenger.showSnackBar(
            SnackBar(content: Text(t('alerts.unfollowed'))),
          );
        }
        await Future.wait([_alerts.refresh(), bookmarks.refresh()]);
      }
    } finally {
      if (mounted) setState(() => _pending.remove('unfollow:$viaNodeId'));
    }
  }

  Future<void> _open(Notice n, {String? navigateTo}) async {
    if (!n.read && n.kind != 'urgent') {
      if (_pending.contains(n.id)) return;
      final session = context.read<Session>();
      setState(() => _pending.add(n.id));
      try {
        await session.api.readAlert(n.id, eventRev: n.eventRev);
        if (mounted) {
          await _alerts.refresh();
          if (n.kind == 'followed_update' && mounted) {
            context.read<BookmarksController?>()?.refresh();
          }
        }
      } on Object catch (e) {
        if (mounted) {
          await _alerts.refresh();
          final stale = e is ApiException && (e.status == 404 || e.status == 409);
          if (!stale && mounted) {
            final msg = localizedError(e, context.read<Appearance>().t);
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(msg)));
          }
        }
      } finally {
        if (mounted) setState(() => _pending.remove(n.id));
      }
    }
    final dest = navigateTo ?? n.path;
    if (mounted && n.kind != 'access_refused' && dest.isNotEmpty) {
      context.go(dest);
    }
  }

  Widget _btn(String key, String label, VoidCallback onPressed) =>
      alertRowButton(
        label: label,
        busy: _pending.contains(key),
        onPressed: onPressed,
      );

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final alerts = context.watch<AlertsController>();
    final now = alerts.now;
    final rows = _rows(now, t);
    return AppScaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Cobalt.space4,
                AppScaffold.utilityHeight + Cobalt.space2,
                Cobalt.space4,
                ProductDock.clearance,
              ),
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    t('alerts.title'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (alerts.known && alerts.error != null) ...[
                  const SizedBox(height: Cobalt.space3),
                  Row(
                    children: [
                      Expanded(child: BlockBanner(message: t('home.partial'))),
                      const SizedBox(width: Cobalt.space2),
                      BlockButton(
                        label: t('common.retry'),
                        size: BlockButtonSize.sm,
                        variant: BlockButtonVariant.secondary,
                        onPressed: alerts.refresh,
                      ),
                    ],
                  ),
                ],
                if (!alerts.known)
                  alerts.error == null
                      ? const BlockLoading()
                      : BlockError(error: alerts.error, onRetry: alerts.refresh)
                else if (rows.isEmpty)
                  BlockEmpty(
                    icon: Icons.notifications_none,
                    title: t('alerts.emptyTitle'),
                    body: t('alerts.emptyBody'),
                  ),
                ...rows,
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _rows(Alerts now, TFn t) {
    final direct = now.directQuiet;
    final followed = now.followedQuiet;
    return [
      if (now.urgent.isNotEmpty) ...[
        alertSectionHeading(context, t('alerts.urgent')),
        for (final n in now.urgent)
          AlertRow(
            notice: n,
            body: t('alerts.reason', {'name': n.from, 'reason': n.note}),
            onTap: () => _open(n),
            action: n.read
                ? null
                : _btn(
                    n.id,
                    t('alerts.markRead'),
                    () => _writeKey(n.id, (s) => s.api.readAlert(n.id)),
                  ),
          ),
      ],
      if (now.late.isNotEmpty) ...[
        alertSectionHeading(
          context,
          now.late.length == 1
              ? t('alerts.lateOne')
              : t('alerts.late', {'n': now.late.length}),
        ),
        _btn(
          'late',
          t('alerts.openLate'),
          () => context.go('/my-work?view=date'),
        ),
        const SizedBox(height: Cobalt.space2),
      ],
      if (now.answers.isNotEmpty) ...[
        alertSectionHeading(
          context,
          t('deadline.yourAnswer', {'n': now.answers.length}),
        ),
        DeadlineAnswers(
          key: const ValueKey('answers'),
          items: now.answers,
          onOpen: (i) => context.go('/alerts?task=${i.id}'),
          onAnswered: () async {},
        ),
      ],
      if (direct.isNotEmpty) ..._directSection(direct, t),
      if (followed.isNotEmpty || now.hiddenFollowedUnread > 0)
        ..._followedSection(followed, now.hiddenFollowedUnread, t),
      if (now.sent.isNotEmpty) ...[
        alertSectionHeading(context, t('alerts.sent')),
        for (final n in now.sent)
          AlertRow(
            notice: n,
            body: t(n.read ? 'alerts.sentRead' : 'alerts.sentUnread', {
              'name': n.to,
            }),
            quiet: true,
            onTap: () => _open(n),
            action: _btn(
              'withdraw:${n.pageId}',
              t('alerts.withdraw'),
              () => _writeKey(
                'withdraw:${n.pageId}',
                (s) => s.api.withdrawUrgent(n.pageId),
              ),
            ),
          ),
      ],
    ];
  }
}
