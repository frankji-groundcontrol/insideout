import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../chrome/time_ago.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';

/// One row on the Alerts page: Cobalt-Neo unread square block, high-contrast
/// title weight, structured body copy, attribution meta, and optional actions.
class AlertRow extends StatelessWidget {
  const AlertRow({
    super.key,
    required this.notice,
    required this.body,
    required this.onTap,
    this.via,
    this.action,
    this.quiet = false,
  });

  final Notice notice;
  final String body;
  final VoidCallback onTap;
  final String? via;
  final Widget? action;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final t = context.read<Appearance>().t;
    final text = Theme.of(context).textTheme;
    final palette = Cobalt.of(context);
    final unread = !quiet && !notice.read;
    final title = notice.title.isEmpty
        ? t('alerts.closedPage.${notice.page?.name}')
        : notice.title;
    final meta = [
      if (notice.projectName.isNotEmpty) notice.projectName,
      if (via != null && via!.isNotEmpty) t('alerts.via', {'title': via!}),
      timeAgo(notice.createdAt, t),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          label: unread ? '${t('alerts.unread')}, $title' : title,
          child: InkWell(
            onTap: onTap,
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
                        color: unread ? palette.fgBrand : Colors.transparent,
                        border: unread
                            ? Border.all(
                                color: palette.strokeStrong,
                                width: Cobalt.borderDivider,
                              )
                            : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: unread
                              ? text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: palette.fgPrimary,
                                )
                              : text.titleSmall,
                        ),
                        Text(body, style: text.bodyMedium),
                        Text(meta, style: text.bodySmall),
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
              left: 10 + Cobalt.space3,
              bottom: Cobalt.space3,
            ),
            child: action,
          ),
      ],
    );
  }
}

/// Shared heading and secondary action button helpers for AlertsPage.
Widget alertSectionHeading(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(top: Cobalt.space6, bottom: Cobalt.space2),
  child: Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  ),
);

Widget alertRowButton({
  required String label,
  required bool busy,
  required VoidCallback onPressed,
}) => Align(
  alignment: AlignmentDirectional.centerStart,
  widthFactor: 1,
  child: IntrinsicWidth(
    child: BlockButton(
      label: label,
      expand: true,
      busy: busy,
      size: BlockButtonSize.sm,
      variant: BlockButtonVariant.secondary,
      onPressed: busy ? null : onPressed,
    ),
  ),
);
