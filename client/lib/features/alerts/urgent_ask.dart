import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/models.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_form.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';

bool _finished(RoadmapNode node) =>
    node.status == 'done' || node.status == 'validated';

/// Urgent requests go to the task owner, else the nearest ancestor's
/// owner or the project owner. Hide the action until a recipient is known.
bool canAskUrgently(
  RoadmapNode node,
  String? userId,
  RoadmapInCharge? inherited,
) {
  final recipient = node.ownerId ?? inherited?.userId;
  return !_finished(node) &&
      userId != null &&
      userId.isNotEmpty &&
      recipient != null &&
      recipient.isNotEmpty &&
      recipient != userId;
}

/// On an unfinished task of someone else's: ask them urgently, or see whether
/// they have read it and take it back.
class UrgentAsk extends StatefulWidget {
  const UrgentAsk({super.key, required this.node});

  final RoadmapNode node;

  @override
  State<UrgentAsk> createState() => _UrgentAskState();
}

class _UrgentAskState extends State<UrgentAsk> {
  RoadmapNode get node => widget.node;
  Future<RoadmapGlance>? _glance;
  var _busy = false;

  @override
  void didUpdateWidget(UrgentAsk oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (node.id != oldWidget.node.id ||
        node.ownerId != oldWidget.node.ownerId) {
      _glance = null;
    }
  }

  Future<void> _ask(BuildContext context) async {
    final t = context.read<Appearance>().t;
    final taskId = node.id;
    final api = context.read<Session>().api;
    final alerts = context.read<AlertsController>();
    final sent = await showBlockForm(
      context: context,
      title: t('alerts.askTitle', {'title': node.title}),
      confirmLabel: t('deadline.send'),
      fields: [
        BlockFormField(
          label: t('alerts.askWhy'),
          multiline: true,
          required: true,
          maxLength: 500,
        ),
      ],
      onSubmit: (values) => api.askUrgently(taskId, values.first.trim()),
    );
    if (sent != null) await alerts.refresh();
  }

  Future<void> _write(
    BuildContext context,
    Future<void> Function(ApiClient api) write,
  ) async {
    final alerts = context.read<AlertsController>();
    final api = context.read<Session>().api;
    if (_busy) return;
    setState(() => _busy = true);
    if (await guardWrite(context, () => write(api))) await alerts.refresh();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    // No controller: a page shown on its own, as in a test.
    final alerts = context.watch<AlertsController?>();
    final session = context.watch<Session>();
    final me = session.user?.id;
    if (alerts == null || me == null || _finished(node)) {
      return const SizedBox.shrink();
    }
    final toMe = alerts.now.urgent.where((n) => n.pageId == node.id);
    if (toMe.isNotEmpty) return _asked(context, toMe);
    final sent = alerts.now.sent.where((n) => n.pageId == node.id).firstOrNull;
    if (sent != null) return _actions(context, sent);

    Widget ask(BuildContext context, RoadmapInCharge? inherited) {
      return canAskUrgently(node, me, inherited)
          ? _actions(context, null)
          : const SizedBox.shrink();
    }

    if (node.ownerId != null) return ask(context, null);

    // The label in the detail view has no user ID. Read the actual person
    // once for this task, not on every refresh of the bell.
    return FutureBuilder(
      key: ValueKey((node.id, node.ownerId)),
      future: _glance ??= session.api.roadmapGlance(node.id),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        if (snap.hasError) {
          return readGate(snap, () => setState(() => _glance = null));
        }
        return ask(context, snap.data?.inCharge);
      },
    );
  }

  /// What others say about it to the reader, who is in charge.
  Widget _asked(BuildContext context, Iterable<Notice> asked) {
    final t = context.watch<Appearance>().t;
    return Padding(
      padding: const EdgeInsets.only(top: Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Cobalt.space2,
        children: [
          BlockTag(label: t('alerts.urgent')),
          for (final n in asked) ...[
            Text(t('alerts.reason', {'name': n.from, 'reason': n.note})),
            if (!n.read)
              _button(
                t('alerts.markRead'),
                () => _write(context, (api) => api.readAlert(n.id)),
              ),
          ],
        ],
      ),
    );
  }

  Widget _button(String label, VoidCallback onPressed, {IconData? icon}) =>
      IntrinsicWidth(
        child: BlockButton(
          label: label,
          icon: icon,
          expand: true,
          size: BlockButtonSize.sm,
          variant: BlockButtonVariant.secondary,
          onPressed: _busy ? null : onPressed,
        ),
      );

  Widget _actions(BuildContext context, Notice? sent) {
    final t = context.watch<Appearance>().t;
    return Padding(
      padding: const EdgeInsets.only(top: Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Cobalt.space2,
        children: [
          if (sent != null)
            Text(
              t(sent.read ? 'alerts.sentRead' : 'alerts.sentUnread', {
                'name': sent.to,
              }),
            ),
          _button(
            t(sent == null ? 'alerts.ask' : 'alerts.withdraw'),
            () => sent == null
                ? _ask(context)
                : _write(context, (api) => api.withdrawUrgent(node.id)),
            icon: sent == null ? Icons.notification_important_outlined : null,
          ),
        ],
      ),
    );
  }
}
