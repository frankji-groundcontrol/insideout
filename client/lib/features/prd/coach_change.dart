import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import 'coach_column.dart';

/// One section the coach wrote: Undo, and what stands behind its plain lines.
/// Whether a quote really carries a line only the person can say, so both are
/// shown side by side.
class CoachChange extends StatefulWidget {
  const CoachChange({
    super.key,
    required this.write,
    this.onUndo,
    this.canUndo = true,
  });

  final PrdWrite write;

  /// Null offers no Undo; a false [canUndo] blocks it for now.
  final void Function(String writeId)? onUndo;
  final bool canUndo;

  @override
  State<CoachChange> createState() => _CoachChangeState();
}

class _CoachChangeState extends State<CoachChange> {
  bool shown = false;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final write = widget.write;
    final undo = widget.onUndo;
    final style = _style(coachInk(context));
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: Cobalt.space3,
            runSpacing: Cobalt.space2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                t('coach.changed', {
                  'section': t('prd.sections.${write.section}'),
                }),
                style: style,
              ),
              if (write.proof.isNotEmpty && !write.undone)
                CoachPrompt(
                  label: t(shown ? 'coach.proof.hide' : 'coach.proof.show'),
                  onTap: () => setState(() => shown = !shown),
                ),
              if (write.undone)
                Text(t('coach.undone'), style: style)
              else if (undo != null)
                CoachPrompt(
                  label: t('coach.undo'),
                  onTap: widget.canUndo ? () => undo(write.id) : null,
                ),
            ],
          ),
          if (shown && !write.undone)
            for (final proof in write.proof) _line(t, proof),
        ],
      ),
    );
  }

  TextStyle _style(Color color) =>
      cobaltSerif(Cobalt.of(context), size: 14, color: color);

  Widget _line(TFn t, LineProof proof) {
    final ink = coachInk(context);
    return Padding(
      padding: const EdgeInsets.only(top: Cobalt.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            proof.line.replaceFirst(RegExp(r'^[\s>*+•-]+'), ''),
            style: _style(ink),
          ),
          Text(
            t('coach.proof.${proof.from}', {'quote': proof.quote}),
            style: _style(ink.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  }
}
