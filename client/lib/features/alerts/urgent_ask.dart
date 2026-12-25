import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/models.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_form.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';

/// On an unfinished task of someone else's: ask them urgently, or see whether
/// they have read it and take it back.
class UrgentAsk extends StatelessWidget {
  const UrgentAsk({super.key, required this.node});

  final RoadmapNode node;

  Future<void> _ask(BuildContext context) async {
    final t = context.read<Appearance>().t;
    final values = await showBlockForm(
      context: context,
      title: t('alerts.askTitle', {'title': node.title}),
      confirmLabel: t('deadline.send'),
      fields: [
        BlockFormField(
          label: t('alerts.askWhy'),
          multiline: true,
          required: true,
        ),
      ],
    );
    if (values == null || !context.mounted) return;
    await _write(
      context,
      (api) => api.askUrgently(node.id, values.first.trim()),
    );
  }

  Future<void> _write(
    BuildContext context,
    Future<void> Function(ApiClient api) write,
  ) async {
    final alerts = context.read<AlertsController>();
    final api = context.read<Session>().api;
    if (await guardWrite(context, () => write(api))) await alerts.refresh();
  }

  @override
  Widget build(BuildContext context) {
    // No controller: a page shown on its own, as in a test.
    final alerts = context.watch<AlertsController?>();
    final mine = node.ownerId == context.read<Session>().user?.id;
    final finished = node.status == 'done' || node.status == 'validated';
    if (alerts == null || mine || finished) return const SizedBox.shrink();
    final t = context.watch<Appearance>().t;
    final sent = alerts.now.sent.where((n) => n.pageId == node.id).firstOrNull;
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
          IntrinsicWidth(
            child: BlockButton(
              label: t(sent == null ? 'alerts.ask' : 'alerts.withdraw'),
              icon: sent == null ? Icons.notification_important_outlined : null,
              expand: true,
              size: BlockButtonSize.sm,
              variant: BlockButtonVariant.secondary,
              onPressed: () => sent == null
                  ? _ask(context)
                  : _write(context, (api) => api.withdrawUrgent(node.id)),
            ),
          ),
        ],
      ),
    );
  }
}
