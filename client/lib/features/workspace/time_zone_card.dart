import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../session/time_zone.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../../widgets/guarded_action.dart';
import 'time_zone_picker.dart';

/// Where a due day ends for the workspace, and for whoever may edit it, the
/// switch to the zone their own device is in or to any other.
class TimeZoneCard extends StatelessWidget {
  const TimeZoneCard({
    super.key,
    required this.workspace,
    required this.onChanged,
    this.device,
    this.zones,
  });

  final Workspace workspace;
  final Future<void> Function() onChanged;

  /// The device's zone, for a test; else the browser's.
  final String? device;

  /// The zones to choose from, for a test; else those the browser knows.
  final List<String>? zones;

  Future<void> _set(BuildContext context, String zone) async {
    final api = context.read<Session>().api;
    final done = await guardWrite(
      context,
      () => api.setWorkspaceTimeZone(workspace, zone),
    );
    if (done) await onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final text = Theme.of(context).textTheme;
    final here = device ?? deviceTimeZone();
    final all = zones ?? timeZones();
    Widget button(String label, IconData icon, VoidCallback onPressed) =>
        IntrinsicWidth(
          child: BlockButton(
            label: label,
            icon: icon,
            size: BlockButtonSize.sm,
            variant: BlockButtonVariant.secondary,
            expand: true,
            onPressed: onPressed,
          ),
        );
    return FieldCard(
      padding: const EdgeInsets.all(Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Cobalt.space1,
        children: [
          Text(
            t('workspace.timeZone', {'zone': workspace.timeZone}),
            style: text.titleSmall,
          ),
          Text(t('workspace.timeZoneHint'), style: text.bodySmall),
          if (workspace.canEdit)
            Padding(
              padding: const EdgeInsets.only(top: Cobalt.space2),
              child: Wrap(
                spacing: Cobalt.space3,
                runSpacing: Cobalt.space3,
                children: [
                  if (here != null && here != workspace.timeZone)
                    button(
                      t('workspace.timeZoneUse', {'zone': here}),
                      Icons.schedule,
                      () => _set(context, here),
                    ),
                  if (all.isNotEmpty)
                    button(
                      t('workspace.timeZoneOther'),
                      Icons.public,
                      () async {
                        final zone = await showTimeZones(context, all);
                        if (zone != null && context.mounted) {
                          await _set(context, zone);
                        }
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
