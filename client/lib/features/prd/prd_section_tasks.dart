import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';

/// Under a PRD section: the roadmap tasks that come from it, each opening its
/// own tree. Nothing for a section with no task.
class PrdSectionTasks extends StatelessWidget {
  const PrdSectionTasks(this.tasks, {super.key});

  final List<PrdTask> tasks;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Cobalt.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('prd.sectionTasks', {'n': tasks.length}),
            style: theme.textTheme.labelMedium,
          ),
          for (final task in tasks)
            InkWell(
              onTap: () => context.go(
                '/projects/${task.projectId}/roadmap/${task.id}?view=canvas',
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Cobalt.space2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(task.title, style: theme.textTheme.titleSmall),
                    Text(
                      [
                        t('roadmap.status.${task.status}'),
                        if (task.ownerName.isNotEmpty) task.ownerName,
                        if (task.changed) t('prd.sectionTaskBehind'),
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: task.changed ? theme.colorScheme.error : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Scrolls the page to [child] once, when [here]: the section a link names.
class ScrollHere extends StatefulWidget {
  const ScrollHere({super.key, required this.here, required this.child});

  final bool here;
  final Widget child;

  @override
  State<ScrollHere> createState() => _ScrollHereState();
}

class _ScrollHereState extends State<ScrollHere> {
  @override
  void initState() {
    super.initState();
    if (!widget.here) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.1);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
