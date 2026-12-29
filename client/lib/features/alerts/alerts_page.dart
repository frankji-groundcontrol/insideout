import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../chrome/time_ago.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import '../deadlines/deadline_answers.dart';
import '../deadlines/show_task.dart';

/// The bell: urgent requests, dates that wait for an answer, and the quiet
/// messages.
class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key, this.taskId});

  /// The task whose details stand over the page (`?task=`), so that a link
  /// from anywhere opens them.
  final String? taskId;

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  /// A write is on its way: a second click would answer twice.
  var _busy = false;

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
    // The address names the task only while it is open.
    if (!left && mounted && widget.taskId == id) {
      Router.neglect(context, () => context.go('/alerts'));
    }
  }

  AlertsController get _alerts => context.read<AlertsController>();

  Future<void> _write(Future<void> Function(Session s) write) async {
    if (_busy) return;
    final session = context.read<Session>();
    setState(() => _busy = true);
    if (await guardWrite(context, () => write(session)) && mounted) {
      await _alerts.refresh();
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Opens what a message is about. A quiet one is read by that (with its
  /// eventRev); a 404 or 409 (superseded update) refreshes without swallowing
  /// the newer unread event.
  Future<void> _open(Notice n) async {
    if (!n.read && n.kind != 'urgent') {
      if (_busy) return;
      final session = context.read<Session>();
      setState(() => _busy = true);
      try {
        await session.api.readAlert(n.id, eventRev: n.eventRev);
        if (mounted) await _alerts.refresh();
      } on Object catch (e) {
        if (mounted) {
          await _alerts.refresh();
          final stale = e is ApiException && (e.status == 404 || e.status == 409);
          if (!stale && mounted) {
            final msg = localizedError(e, context.read<Appearance>().t);
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
          }
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    if (mounted && n.kind != 'access_refused' && n.path.isNotEmpty) {
      context.go(n.path);
    }
  }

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

  List<Widget> _rows(Alerts now, TFn t) => [
    if (now.urgent.isNotEmpty) ...[
      _heading(t('alerts.urgent')),
      for (final n in now.urgent)
        _row(
          n,
          t('alerts.reason', {'name': n.from, 'reason': n.note}),
          action: n.read
              ? null
              : _button(
                  t('alerts.markRead'),
                  () => _write((s) => s.api.readAlert(n.id)),
                ),
        ),
    ],
    if (now.late.isNotEmpty) ...[
      _heading(
        now.late.length == 1
            ? t('alerts.lateOne')
            : t('alerts.late', {'n': now.late.length}),
      ),
      _button(t('alerts.openLate'), () => context.go('/my-work?view=date')),
    ],
    if (now.answers.isNotEmpty) ...[
      _heading(t('deadline.yourAnswer', {'n': now.answers.length})),
      DeadlineAnswers(
        key: const ValueKey('answers'),
        items: now.answers,
        onOpen: (i) => context.go('/alerts?task=${i.id}'),
        onAnswered: () async {}, // an answer reads the alerts again itself
      ),
    ],
    if (now.quiet.isNotEmpty) ...[
      _heading(t('alerts.messages')),
      if (now.quiet.any((n) => !n.read))
        _button(
          t('alerts.markAllRead'),
          () => _write((s) => s.api.readAlert('quiet')),
        ),
      for (final n in now.quiet)
        _row(
          n,
          [
            t('alerts.${n.kind}', {
              'name': n.from.isEmpty ? t('alerts.goneName') : n.from,
              'date': n.note,
            }),
            if (n.kind == 'followed_update' && n.note.isNotEmpty)
              if (t('alerts.followed_update.${n.note}')
                  case final detail
                  when detail != 'alerts.followed_update.${n.note}')
                detail,
            // For a date the note is the day, which the sentence has.
            if (const {
                  'access_asked',
                  'assigned',
                  'returned',
                  'review_rejected',
                }.contains(n.kind) &&
                n.note.isNotEmpty)
              n.note,
          ].join(' — '),
          action: n.kind == 'access_asked' && n.page != null
              ? Wrap(
                  spacing: Cobalt.space2,
                  runSpacing: Cobalt.space2,
                  children: [
                    _button(
                      t('alerts.letView'),
                      () => _write(
                        (s) => s.api.sharePage(n.page!, n.pageId, n.fromId, (
                          level: 'view',
                          below: true,
                        )),
                      ),
                    ),
                    _button(
                      t('alerts.notNow'),
                      () => _write((s) => s.api.refuseAccess(n.id)),
                    ),
                  ],
                )
              : null,
        ),
    ],
    if (now.sent.isNotEmpty) ...[
      _heading(t('alerts.sent')),
      for (final n in now.sent)
        _row(
          n,
          t(n.read ? 'alerts.sentRead' : 'alerts.sentUnread', {'name': n.to}),
          quiet: true,
          action: _button(
            t('alerts.withdraw'),
            () => _write((s) => s.api.withdrawUrgent(n.pageId)),
          ),
        ),
    ],
  ];

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: Cobalt.space6, bottom: Cobalt.space2),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  Widget _button(String label, VoidCallback onPressed) => Align(
    alignment: AlignmentDirectional.centerStart,
    widthFactor: 1,
    child: IntrinsicWidth(
      child: BlockButton(
        label: label,
        expand: true,
        size: BlockButtonSize.sm,
        variant: BlockButtonVariant.secondary,
        onPressed: _busy ? null : onPressed,
      ),
    ),
  );

  /// One message; an unread one has a filled dot and says so. The squares on
  /// this page are the state of a task.
  Widget _row(Notice n, String says, {Widget? action, bool quiet = false}) {
    final t = context.read<Appearance>().t;
    final text = Theme.of(context).textTheme;
    final palette = Cobalt.of(context);
    final unread = !quiet && !n.read;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          child: InkWell(
            onTap: () => _open(n),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Cobalt.space2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Cobalt.space3,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: unread ? palette.brand : null,
                      ),
                      child: unread
                          ? Semantics(label: t('alerts.unread'))
                          : null,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          n.title.isEmpty
                              ? t('alerts.closedPage.${n.page?.name}')
                              : n.title,
                          style: text.titleSmall,
                        ),
                        Text(says, style: text.bodyMedium),
                        Text(
                          [
                            if (n.projectName.isNotEmpty) n.projectName,
                            timeAgo(n.createdAt, t),
                          ].join(' · '),
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (action != null)
          Padding(
            padding: const EdgeInsets.only(
              left: 10 + Cobalt.space3, // the dot and its gap
              bottom: Cobalt.space3,
            ),
            child: action,
          ),
      ],
    );
  }
}
