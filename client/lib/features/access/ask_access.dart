import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_form.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';

/// Asks whoever is in charge of a page to open it to the reader; says so once
/// asked.
class AskAccessButton extends StatefulWidget {
  const AskAccessButton({
    super.key,
    required this.kind,
    required this.id,
    this.name = '',
  });

  final PageKind kind;
  final String id;

  /// Whom it goes to, when known.
  final String name;

  @override
  State<AskAccessButton> createState() => _AskAccessButtonState();
}

class _AskAccessButtonState extends State<AskAccessButton> {
  var _asked = false;

  Future<void> _ask() async {
    final t = context.read<Appearance>().t;
    final api = context.read<Session>().api;
    final alerts = context.read<AlertsController?>();
    final sent = await showBlockForm(
      context: context,
      title: t('access.ask'),
      confirmLabel: t('deadline.send'),
      fields: [
        BlockFormField(
          label: t('access.askWhy'),
          multiline: true,
          maxLength: 500,
        ),
      ],
      onSubmit: (values) =>
          api.askAccess(widget.kind, widget.id, values.first.trim()),
    );
    if (sent == null) return;
    if (mounted) setState(() => _asked = true);
    await alerts?.refresh();
    // From here the server's list says it, until there is an answer.
    if (mounted && (alerts?.now.asked.contains(widget.id) ?? false)) {
      setState(() => _asked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    // The server lists a request it has passed on; it does not say so when it
    // has none, for that would tell whether the page exists.
    if (context.watch<AlertsController?>()?.now.asked.contains(widget.id) ??
        false) {
      return Text(t('access.asked'));
    }
    if (_asked) return Text(t('access.askedMaybe'));
    return IntrinsicWidth(
      child: BlockButton(
        label: widget.name.isEmpty
            ? t('access.ask')
            : t('access.askName', {'name': widget.name}),
        icon: Icons.lock_open_outlined,
        expand: true,
        size: BlockButtonSize.sm,
        variant: BlockButtonVariant.secondary,
        onPressed: _ask,
      ),
    );
  }
}

/// One button for each task in [links] the reader cannot open.
class AskAccessToLinks extends StatelessWidget {
  const AskAccessToLinks(this.links, {super.key});

  final List<RoadmapLink> links;

  @override
  Widget build(BuildContext context) {
    final closed = {
      for (final l in links)
        if (l.restricted) l.id: l.ownerName,
    };
    if (closed.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Cobalt.space2),
      child: Wrap(
        spacing: Cobalt.space2,
        runSpacing: Cobalt.space2,
        children: [
          for (final MapEntry(key: id, value: name) in closed.entries)
            AskAccessButton(
              key: ValueKey(id),
              kind: PageKind.task,
              id: id,
              name: name,
            ),
        ],
      ),
    );
  }
}

/// [readGate] for a page someone may be kept out of: "not found" also stands
/// for "not open to you", so it offers to ask.
Widget pageGate(
  AsyncSnapshot<Object?> snap,
  VoidCallback onRetry, {
  required PageKind kind,
  required String id,
}) => readGate(
  snap,
  onRetry,
  closed: Builder(
    builder: (context) {
      final t = context.watch<Appearance>().t;
      return BlockEmpty(
        icon: Icons.lock_outline,
        title: t('access.closedTitle'),
        body: t('access.closedBody'),
        action: AskAccessButton(kind: kind, id: id),
      );
    },
  ),
);

/// The same for a workspace. Nobody can be asked from here: its people give
/// out its code.
Widget workspaceGate(AsyncSnapshot<Object?> snap, VoidCallback onRetry) =>
    readGate(
      snap,
      onRetry,
      closed: Builder(
        builder: (context) {
          final t = context.watch<Appearance>().t;
          return BlockEmpty(
            icon: Icons.lock_outline,
            title: t('access.closedWorkspaceTitle'),
            body: t('access.closedWorkspaceBody'),
          );
        },
      ),
    );
