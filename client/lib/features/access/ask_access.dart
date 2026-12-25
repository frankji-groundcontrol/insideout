import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_form.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../widgets/guarded_action.dart';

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
    final values = await showBlockForm(
      context: context,
      title: t('access.ask'),
      confirmLabel: t('deadline.send'),
      fields: [BlockFormField(label: t('access.askWhy'), multiline: true)],
    );
    if (values == null || !mounted) return;
    final done = await guardWrite(
      context,
      () => api.askAccess(widget.kind, widget.id, values.first.trim()),
    );
    if (done && mounted) setState(() => _asked = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    if (_asked) return Text(t('access.asked'));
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
