import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/cobalt.dart';
import '../prd/coach_chat.dart';
import '../prd/coach_window.dart';
import '../project/plan_coach.dart';
import '../project/roadmap_controller.dart';
import '../project/roadmap_window_layer.dart';
import 'my_work_data.dart';

/// The plan coach over My Work. A chat is about one project: that of the open
/// task or the only one, else the person picks.
class MyWorkCoach extends StatefulWidget {
  const MyWorkCoach({
    super.key,
    required this.work,
    required this.taskId,
    required this.onOpen,
    required this.onChanged,
  });

  final MyWork work;
  final String? taskId;

  /// Opens a task of [work] on this page.
  final void Function(String taskId) onOpen;

  /// The plan was changed from the coach.
  final Future<void> Function() onChanged;

  @override
  State<MyWorkCoach> createState() => _MyWorkCoachState();
}

class _MyWorkCoachState extends State<MyWorkCoach> {
  /// The project of the chat. Once the window was open it stays, whichever
  /// task the person looks at, so a reply under way is not lost.
  String? _project;

  /// They asked for the list of projects.
  bool _choosing = false;

  /// The window showed the list, so the chat that takes its place is open.
  bool _picked = false;

  Map<String, String> get _projects => {
    for (final r in widget.work.roots) r.read.projectId: r.read.projectName,
  };

  String? _auto(Map<String, String> projects) => projects.length == 1
      ? projects.keys.single
      : widget.work.task(widget.taskId)?.projectId;

  @override
  Widget build(BuildContext context) {
    final projects = _projects;
    final id = _choosing ? null : _project ?? _auto(projects);
    if (id == null) {
      return CoachWindow(
        key: const ValueKey('projects'),
        title: 'coach.planTitle',
        startOpen: _choosing,
        replies: 0,
        child: _Projects(
          projects: projects,
          onPick: (id) => setState(() {
            _project = id;
            _choosing = false;
            _picked = true;
          }),
        ),
      );
    }
    return _ProjectCoach(
      key: ValueKey(id),
      projectId: id,
      startOpen: _picked,
      work: widget.work,
      onOpen: widget.onOpen,
      onChanged: widget.onChanged,
      onStarted: () => _project = id,
      name: projects.length > 1 ? projects[id] : null,
      onSwitch: () => setState(() => _choosing = true),
    );
  }
}

/// The coach on one project, reading its plan without the live streams.
class _ProjectCoach extends StatefulWidget {
  const _ProjectCoach({
    super.key,
    required this.projectId,
    required this.startOpen,
    required this.work,
    required this.onOpen,
    required this.onChanged,
    required this.onStarted,
    required this.name,
    required this.onSwitch,
  });

  final String projectId;
  final bool startOpen;
  final MyWork work;
  final void Function(String taskId) onOpen;
  final Future<void> Function() onChanged;
  final VoidCallback onStarted;

  /// Null when there is no other project to switch to.
  final String? name;
  final VoidCallback onSwitch;

  @override
  State<_ProjectCoach> createState() => _ProjectCoachState();
}

class _ProjectCoachState extends State<_ProjectCoach> {
  late final _c = RoadmapController(
    context.read<Session>().api,
    projectId: widget.projectId,
    live: false,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// A task of theirs opens beside the tree. On a phone the coach covers the
  /// page, and a task of someone else is not on it: those open on the roadmap.
  void _open(String id) {
    final wide = MediaQuery.sizeOf(context).width >= Cobalt.bpWide;
    wide && widget.work.task(id) != null
        ? widget.onOpen(id)
        : context.go('/projects/${widget.projectId}/roadmap/$id');
  }

  @override
  Widget build(BuildContext context) => RoadmapWindowScope(
    changes: _c.changes,
    tap: _open,
    open: _open,
    drill: _open,
    child: PlanCoach(
      controller: _c,
      startOpen: widget.startOpen,
      mine: [
        for (final r in widget.work.roots)
          if (r.read.projectId == widget.projectId) r.read.node.id,
      ],
      project: widget.name,
      onSwitch: widget.onSwitch,
      onStarted: widget.onStarted,
      onChanged: widget.onChanged,
    ),
  );
}

class _Projects extends StatelessWidget {
  const _Projects({required this.projects, required this.onPick});

  final Map<String, String> projects;
  final void Function(String id) onPick;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.symmetric(vertical: Cobalt.space6),
    children: [
      CoachLine(context.watch<Appearance>().t('coach.pickProject')),
      for (final MapEntry(key: id, value: name) in projects.entries)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Cobalt.space6,
            Cobalt.space3,
            Cobalt.space6,
            0,
          ),
          child: BlockButton(
            label: name,
            variant: BlockButtonVariant.secondary,
            expand: true,
            onPressed: () => onPick(id),
          ),
        ),
    ],
  );
}
