import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../session/time_zone_stub.dart'
    if (dart.library.js_interop) '../../session/time_zone_web.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../../widgets/guarded_action.dart';

/// Where a due day ends for the workspace, and for whoever may edit it, the
/// switch to the zone their own device is in.
class TimeZoneCard extends StatelessWidget {
  const TimeZoneCard({
    super.key,
    required this.workspace,
    required this.onChanged,
    this.device,
  });

  final Workspace workspace;
  final Future<void> Function() onChanged;

  /// The device's zone, for a test; else the browser's.
  final String? device;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final text = Theme.of(context).textTheme;
    final here = device ?? deviceTimeZone();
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
          if (workspace.canEdit && here != null && here != workspace.timeZone)
            Padding(
              padding: const EdgeInsets.only(top: Cobalt.space2),
              child: BlockButton(
                label: t('workspace.timeZoneUse', {'zone': here}),
                icon: Icons.schedule,
                size: BlockButtonSize.sm,
                variant: BlockButtonVariant.secondary,
                onPressed: () async {
                  final api = context.read<Session>().api;
                  final done = await guardWrite(
                    context,
                    () => api.setWorkspaceTimeZone(workspace, here),
                  );
                  if (done) await onChanged();
                },
              ),
            ),
        ],
      ),
    );
  }
}
