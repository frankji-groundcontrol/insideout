import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/bookmarks.dart';
import 'roadmap_summary_card.dart';

/// One root of "My work", rendered through the shared [RoadmapSummaryCard]
/// and merging bookmark unread count when the root is also bookmarked.
class MyWorkRootCard extends StatelessWidget {
  const MyWorkRootCard(this.root, {super.key});

  final MyRoadmapRoot root;

  @override
  Widget build(BuildContext context) {
    final bookmarks = context.watch<BookmarksController?>();
    final bm = bookmarks?.find(root.read.node.id);
    return RoadmapSummaryCard(
      read: root.read,
      onTap: () => openSummaryCard(
        context,
        root.read,
        preserveNodeId: bookmarks?.contains(root.read.node.id) ?? false,
      ),
      lateCount: root.late > (bm?.late ?? 0) ? root.late : (bm?.late ?? 0),
      unreadCount: bm?.unreadCount ?? 0,
      now: root.now,
      waitsOn: root.waitsOn,
      blocking: root.blocking,
      assignedInside: root.assignedInside,
    );
  }
}
