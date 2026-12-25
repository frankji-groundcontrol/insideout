import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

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
import '../deadlines/deadlines_page.dart' show DeadlineRow;

/// The bell: urgent requests, dates that wait for an answer, and the quiet
/// messages.
class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key});

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _alerts.refresh();
    });
  }

  AlertsController get _alerts => context.read<AlertsController>();

  Future<void> _write(Future<void> Function(Session s) write) async {
    final session = context.read<Session>();
    if (await guardWrite(context, () => write(session)) && mounted) {
      await _alerts.refresh();
    }
  }

  /// Opens what a message is about. A quiet one is read by that; an urgent
  /// one only by its button.
  Future<void> _open(Notice n) async {
    if (!n.read && n.kind != 'urgent') {
      await _write((s) => s.api.readAlert(n.id));
    }
    if (mounted) context.go(n.path);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final now = context.watch<AlertsController>().now;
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
                if (rows.isEmpty)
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
      for (final i in now.answers)
        DeadlineRow(
          key: ValueKey(i.id),
          item: i,
          onOpen: () => context.go(
            '/projects/${i.projectId}/roadmap/${i.id}?view=canvas',
          ),
          onAnswered: (_) => _alerts.refresh(),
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
            t('alerts.${n.kind}', {'name': n.from, 'date': n.note}),
            if (n.kind == 'access_asked' && n.note.isNotEmpty) n.note,
          ].join(' — '),
          action: n.kind == 'access_asked'
              ? _button(
                  t('alerts.letView'),
                  () => _write(
                    (s) => s.api.sharePage(n.page, n.pageId, n.fromId, (
                      level: 'view',
                      below: true,
                    )),
                  ),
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
    child: IntrinsicWidth(
      child: BlockButton(
        label: label,
        expand: true,
        size: BlockButtonSize.sm,
        variant: BlockButtonVariant.secondary,
        onPressed: onPressed,
      ),
    ),
  );

  /// One message; an unread one has a filled mark and says so.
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
                      color: unread ? palette.brand : palette.strokeSubtle,
                      child: unread
                          ? Semantics(label: t('alerts.unread'))
                          : null,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.title, style: text.titleSmall),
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
              left: Cobalt.space6,
              bottom: Cobalt.space3,
            ),
            child: action,
          ),
      ],
    );
  }
}
