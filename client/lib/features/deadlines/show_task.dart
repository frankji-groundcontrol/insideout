import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/alerts.dart';
import '../../session/session.dart';
import '../../widgets/guarded_action.dart';
import '../project/roadmap_node_card.dart';
import '../project/roadmap_node_detail.dart';
import '../project/roadmap_tree.dart';

/// Opens a task's details over the page, with the way to its own tree and, for
/// whoever may write it, its Edit. True
/// when the reader took that way, and so left the page. [names]: people by id,
/// for the one in charge from above.
Future<bool> showTask(
  BuildContext context,
  String taskId, {
  Map<String, String> names = const {},
  Future<void> Function()? onReload,
}) async {
  RoadmapNodeRead? read;
  final me = context.read<Session>().user;
  final done = await guardWrite(context, () async {
    read = await context.read<Session>().api.readRoadmapNode(taskId);
  }, failedKey: 'myWork.openFailed');
  if (!done || !context.mounted) return false;
  final RoadmapNodeRead(:node, :ancestors, :projectId) = read!;
  var left = false;
  Future<void>? editing;
  final alerts = context.read<AlertsController?>();
  final menu = RoadmapNodeMenu(
    projectId: projectId,
    node: node,
    onReload: () async {
      await onReload?.call();
      await alerts?.refresh();
    },
    descendants: 0,
    // Who owns it is changed on the roadmap, where the plan is in view.
    planWriter: false,
    parentWritable: false,
    inheritedOwner: null,
    moves: (up: null, down: null),
    openedRoot: false,
  );
  await showRoadmapNodeDetail(
    context,
    node,
    inheritedOwner: roadmapInheritedOwner(
      [node],
      node,
      above: ancestors,
      names: {if (me != null) me.id: me.username, ...names},
    ),
    onReload: onReload,
    onFocus: () {
      left = true;
      context.go('/projects/$projectId/roadmap/$taskId?view=canvas');
    },
    onEdit: node.canWrite ? () => editing = menu.edit(context) : null,
  );
  await editing;
  return left;
}
