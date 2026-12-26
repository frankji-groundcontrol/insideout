import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';

/// The API returns all invitations, newest first. Show them in batches
/// without losing the reader's place when revoking an older invitation.
class InvitationLedger extends StatefulWidget {
  const InvitationLedger({
    super.key,
    required this.invitations,
    required this.busy,
    required this.onRevoke,
  });

  final List<Map<String, dynamic>> invitations;
  final bool busy;
  final ValueChanged<Map<String, dynamic>> onRevoke;

  @override
  State<InvitationLedger> createState() => _InvitationLedgerState();
}

class _InvitationLedgerState extends State<InvitationLedger> {
  static const _batch = 10;
  int _shown = _batch;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final invite in widget.invitations.take(_shown))
          _InvitationRow(
            invitation: invite,
            onRevoke: widget.busy ? null : () => widget.onRevoke(invite),
          ),
        if (widget.invitations.length > _shown)
          BlockButton(
            label: t('admin.showMore'),
            size: BlockButtonSize.sm,
            variant: BlockButtonVariant.secondary,
            onPressed: () => setState(() => _shown += _batch),
          ),
      ],
    );
  }
}

class _InvitationRow extends StatelessWidget {
  const _InvitationRow({required this.invitation, required this.onRevoke});

  final Map<String, dynamic> invitation;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final expires = DateTime.tryParse(invitation['expiresAt'] ?? '')?.toLocal();
    final used = invitation['usedAt'] != null;
    final revoked = invitation['revokedAt'] != null;
    final expired = expires != null && !expires.isAfter(DateTime.now());
    final open = !used && !revoked && !expired;
    final (label, tone) = used
        ? (t('admin.stateUsed'), BlockTone.neutral)
        : revoked
        ? (t('admin.stateRevoked'), BlockTone.neutral)
        : expired
        ? (t('admin.stateExpired'), BlockTone.warning)
        : (t('admin.stateOpen'), BlockTone.info);
    final styles = Theme.of(context).textTheme;
    final dates = MaterialLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space3),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(invitation['email'] ?? '', style: styles.bodyMedium),
                if (expires != null && open)
                  Text(
                    t('admin.expires', {
                      'date':
                          '${dates.formatCompactDate(expires)} '
                          '${dates.formatTimeOfDay(TimeOfDay.fromDateTime(expires))}',
                    }),
                    style: styles.bodySmall,
                  )
                else if (expired && !used && !revoked)
                  Text(
                    dates.formatCompactDate(expires),
                    style: styles.bodySmall,
                  ),
              ],
            ),
          ),
          const SizedBox(width: Cobalt.space2),
          BlockBadge(label: label, tone: tone),
          if (open) ...[
            const SizedBox(width: Cobalt.space2),
            BlockIconButton(
              icon: Icons.block,
              tooltip: t('admin.revoke'),
              onPressed: onRevoke,
            ),
          ],
        ],
      ),
    );
  }
}
