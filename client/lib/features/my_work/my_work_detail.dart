import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../project/roadmap_node_card.dart';
import '../project/roadmap_node_detail.dart';
import '../project/roadmap_tree.dart';
import 'my_work_data.dart';

/// One task opened from My Work: its path, its details, the roadmap's own
/// menu to change it, and the button that opens it as its own full tree. Key it
/// by task and load, so evidence and history are read again after a change.
class MyWorkDetail extends StatefulWidget {
  const MyWorkDetail({
    super.key,
    required this.work,
    required this.node,
    required this.onReload,
    required this.onClose,
  });

  final MyWork work;
  final RoadmapNode node;
  final Future<void> Function() onReload;
  final VoidCallback onClose;

  @override
  State<MyWorkDetail> createState() => _MyWorkDetailState();
}

class _MyWorkDetailState extends State<MyWorkDetail> {
  /// Whether the person may change the whole plan, for the menu.
  var _planWriter = false;
  var _projectEditor = false;

  @override
  void initState() {
    super.initState();
    context
        .read<Session>()
        .api
        .getProject(widget.node.projectId)
        .then((p) {
          if (!mounted) return;
          setState(() {
            _planWriter = p.project.canWritePlan;
            _projectEditor = p.project.canEdit;
          });
        })
        // The menu then hides what only a plan writer may do.
        .catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    final MyWork(:all) = widget.work;
    final node = widget.node;
    final inherited = roadmapInheritedOwner(all, node);
    return FieldCard(
      padding: const EdgeInsets.all(Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IntrinsicWidth(
                    child: BlockButton(
                      label: t('myWork.focus'),
                      icon: Icons.account_tree_outlined,
                      expand: true, // cut short on a phone
                      size: BlockButtonSize.sm,
                      onPressed: () => context.go(
                        '/projects/${node.projectId}/roadmap/${node.id}?view=canvas',
                      ),
                    ),
                  ),
                ),
              ),
              RoadmapNodeMenu(
                projectId: node.projectId,
                node: node,
                onReload: widget.onReload,
                descendants: roadmapDescendantCount(all, node),
                planWriter: _planWriter,
                parentWritable: roadmapParentWritable(
                  all,
                  node,
                  projectEditor: _projectEditor,
                ),
                inheritedOwner: inherited,
                moves: roadmapMoves(all, node),
                openedRoot: false,
              ),
              BlockIconButton(
                icon: Icons.close,
                tooltip: t('common.close'),
                onPressed: widget.onClose,
              ),
            ],
          ),
          const SizedBox(height: Cobalt.space4),
          Text(
            widget.work.pathOf(node).join(' › '),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: Cobalt.space1),
          Text(node.title, style: theme.textTheme.titleLarge),
          const SizedBox(height: Cobalt.space2),
          RoadmapNodeDetailBody(
            node: node,
            inheritedOwner: inherited,
            onReload: widget.onReload,
          ),
        ],
      ),
    );
  }
}
