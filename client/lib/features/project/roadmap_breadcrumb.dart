import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../api/models.dart';
import '../../theme/block_focus.dart';
import '../../theme/cobalt.dart';

/// The path from the project's whole tree down to the opened node's parent.
/// When [showCurrent] is false (default when the big heading sits immediately
/// beneath it), avoids repeating the active node title.
class RoadmapBreadcrumb extends StatelessWidget {
  const RoadmapBreadcrumb({
    super.key,
    required this.projectId,
    required this.read,
    this.onAncestor,
    this.showCurrent = false,
  });

  final String projectId;
  final Future<RoadmapNodeRead> read;
  final void Function(String nodeId)? onAncestor;
  final bool showCurrent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    return FutureBuilder(
      future: read,
      builder: (context, snap) {
        final r = snap.data;
        if (r == null) return const SizedBox.shrink();
        Widget link(String label, String path, [String? id]) {
          void go() => id != null && onAncestor != null
              ? onAncestor!(id)
              : GoRouter.maybeOf(context)?.go(path);
          return BlockFocus(
            apart: true,
            onActivate: go,
            child: Semantics(
              link: true,
              child: InkWell(
                onTap: go,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: palette.fgBrand,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        const sep = Text(' / ');
        return Padding(
          padding: const EdgeInsets.only(bottom: Cobalt.space1),
          child: Wrap(
            key: const Key('roadmap-breadcrumb'),
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              link(r.projectName, '/projects/$projectId/roadmap'),
              for (final a in r.ancestors) ...[
                sep,
                link(a.title, '/projects/$projectId/roadmap/${a.id}', a.id),
              ],
              if (showCurrent) ...[
                sep,
                Text(r.node.title, style: theme.textTheme.bodyMedium),
              ],
            ],
          ),
        );
      },
    );
  }
}
