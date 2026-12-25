import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';
import '../../widgets/rich_markdown.dart';

/// The mark of a task that comes from a PRD section, on every place a task
/// shows; it stands out once a commit has changed that section.
class PrdLinkMark extends StatelessWidget {
  const PrdLinkMark(this.link, {super.key});

  final PrdLink link;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final palette = Cobalt.of(context);
    return Tooltip(
      message: t(link.changed ? 'roadmap.prdChangedMark' : 'roadmap.prdMark', {
        'section': t('prd.sections.${link.section}'),
      }),
      child: Icon(
        link.changed ? Icons.difference_outlined : Icons.description_outlined,
        size: 16,
        color: link.changed
            ? Theme.of(context).colorScheme.error
            : palette.fgMuted,
      ),
    );
  }
}

/// On a task opened as its own tree: names its PRD section and opens the text.
class PrdLinkButton extends StatelessWidget {
  const PrdLinkButton({super.key, required this.node, required this.onReload});

  /// A node with a PRD link.
  final RoadmapNode node;
  final Future<void> Function() onReload;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final link = node.prd!;
    final section = t('prd.sections.${link.section}');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Cobalt.space2),
      child: IntrinsicWidth(
        child: BlockButton(
          label: t(
            link.changed ? 'roadmap.prdChangedMark' : 'roadmap.prdMark',
            {'section': section},
          ),
          icon: link.changed
              ? Icons.difference_outlined
              : Icons.description_outlined,
          // Within IntrinsicWidth: its own width, cut short on a phone.
          expand: true,
          size: BlockButtonSize.sm,
          variant: BlockButtonVariant.secondary,
          onPressed: () => showBlockModal<void>(
            context: context,
            title: t('roadmap.prdFrom'),
            body: PrdLinkDetail(node: node, link: link, onReload: onReload),
          ),
        ),
      ),
    );
  }
}

/// In a task's details: the PRD section's committed text, what it was before
/// when a commit has changed it, and the way to the PRD.
class PrdLinkDetail extends StatefulWidget {
  const PrdLinkDetail({
    super.key,
    required this.node,
    required this.link,
    this.onReload,
  });

  final RoadmapNode node;
  final PrdLink link;

  /// Reloads the tree once the person marks the changed text as checked.
  final Future<void> Function()? onReload;

  @override
  State<PrdLinkDetail> createState() => _PrdLinkDetailState();
}

class _PrdLinkDetailState extends State<PrdLinkDetail> {
  late Future<PrdLinkText> _text;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PrdLinkDetail old) {
    super.didUpdateWidget(old);
    if (old.link.prdId != widget.link.prdId ||
        old.link.section != widget.link.section ||
        old.link.changed != widget.link.changed) {
      _load();
    }
  }

  void _load() {
    _text = context.read<Session>().api.nodePrdText(widget.node.id);
  }

  /// Linking the same section again takes its current text as seen.
  Future<void> _checked() async {
    final api = context.read<Session>().api;
    final done = await guardWrite(
      context,
      () => api.linkNodePrd(widget.node.id, section: widget.link.section),
    );
    if (!done || !mounted) return;
    setState(_load);
    await widget.onReload?.call();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final theme = Theme.of(context);
    final PrdLink(:prdId, :title, :section) = widget.link;
    Widget text(String text) => RichMarkdown(
      text.trim().isEmpty ? t('roadmap.prdEmpty') : text,
      style: theme.textTheme.bodyMedium!,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Cobalt.space2,
      children: [
        Text(
          '$title · ${t('prd.sections.$section')}',
          style: theme.textTheme.bodySmall,
        ),
        FutureBuilder(
          future: _text,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done || !snap.hasData) {
              return readGate(snap, () => setState(_load));
            }
            final PrdLinkText(text: now, :before) = snap.data!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Cobalt.space2,
              children: [
                if (before != null)
                  Text(
                    t('roadmap.prdChanged'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                text(now),
                if (before != null) ...[
                  Text(
                    t('roadmap.prdBefore'),
                    style: theme.textTheme.labelMedium,
                  ),
                  text(before),
                  if (widget.node.canWrite)
                    BlockButton(
                      label: t('roadmap.prdChecked'),
                      icon: Icons.check,
                      size: BlockButtonSize.sm,
                      onPressed: _checked,
                    ),
                ],
              ],
            );
          },
        ),
        BlockButton(
          label: t('roadmap.prdOpen'),
          icon: Icons.description_outlined,
          size: BlockButtonSize.sm,
          variant: BlockButtonVariant.secondary,
          onPressed: () => context.go('/prd/$prdId?section=$section'),
        ),
      ],
    );
  }
}

/// "PRD section…": picks the PRD and the section a task comes from, or drops
/// the link.
Future<void> editPrdLink(
  BuildContext context, {
  required RoadmapNode node,
  required Future<void> Function() onReload,
}) async {
  final api = context.read<Session>().api;
  final t = context.read<Appearance>().t;
  final navigator = Navigator.of(context);
  var prds = const <WorkspacePrd>[];
  final read = await guardWrite(context, () async {
    final project = await api.getProject(node.projectId);
    prds = await api.listWorkspacePrds(project.project.workspaceId);
  });
  if (!read || !context.mounted) return;
  // The linked PRD, else the one this project was built from.
  var prdId =
      node.prd?.prdId ??
      prds.where((p) => p.projectId == node.projectId).firstOrNull?.id ??
      prds.firstOrNull?.id;
  var section = node.prd?.section ?? 'requirements';
  final pick = await showBlockModal<String>(
    context: context,
    title: t('roadmap.prdLink'),
    body: prds.isEmpty
        ? Text(t('roadmap.prdNone'))
        : StatefulBuilder(
            builder: (_, setLocal) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Cobalt.space4,
              children: [
                Text(t('roadmap.prdLinkHint')),
                BlockSelect<String>(
                  label: t('roadmap.prdPick'),
                  value: prdId,
                  options: [
                    for (final p in prds) (value: p.id, label: p.title),
                  ],
                  onChanged: (v) => setLocal(() => prdId = v),
                ),
                BlockSelect<String>(
                  label: t('roadmap.prdSectionPick'),
                  value: section,
                  options: [
                    for (final key in prdSectionKeys)
                      (value: key, label: t('prd.sections.$key')),
                  ],
                  onChanged: (v) => setLocal(() => section = v ?? section),
                ),
              ],
            ),
          ),
    footer: [
      if (node.prd != null)
        BlockButton(
          label: t('roadmap.prdUnlink'),
          variant: BlockButtonVariant.secondary,
          onPressed: () => navigator.pop(''),
        ),
      BlockButton(
        label: t('common.cancel'),
        variant: BlockButtonVariant.secondary,
        onPressed: () => navigator.pop(),
      ),
      if (prds.isNotEmpty)
        BlockButton(
          label: t('roadmap.save'),
          onPressed: () => navigator.pop(section),
        ),
    ],
  );
  if (pick == null || !context.mounted) return;
  final done = await guardWrite(
    context,
    () => api.linkNodePrd(
      node.id,
      section: pick,
      prdId: pick.isEmpty ? null : prdId,
    ),
  );
  if (done && context.mounted) await onReload();
}
