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
    final ink = coachInk(context);
    final showProof = write.proof.isNotEmpty && !write.undone;
    final showUndo = !write.undone && undo != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space4),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Cobalt.space3),
        decoration: BoxDecoration(
          color: Cobalt.dark.surfaceRaised,
          border: Border(
            top: BorderSide(
              color: Cobalt.dark.strokeSubtle,
              width: Cobalt.borderDivider,
            ),
            right: BorderSide(
              color: Cobalt.dark.strokeSubtle,
              width: Cobalt.borderDivider,
            ),
            bottom: BorderSide(
              color: Cobalt.dark.strokeSubtle,
              width: Cobalt.borderDivider,
            ),
            left: BorderSide(
              color: write.undone ? Cobalt.dark.strokeSubtle : Cobalt.hue500,
              width: 3,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    t('coach.changed', {
                      'section': t('prd.sections.${write.section}'),
                    }),
                    style: _style(ink, weight: FontWeight.w600),
                  ),
                ),
                if (write.undone) ...[
                  const SizedBox(width: Cobalt.space2),
                  Text(
                    t('coach.undone'),
                    style: _style(ink.withValues(alpha: 0.65)),
                  ),
                ],
              ],
            ),
            if (showProof || showUndo) ...[
              const SizedBox(height: Cobalt.space2),
              Wrap(
                spacing: Cobalt.space2,
                runSpacing: Cobalt.space2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (showProof)
                    Tooltip(
                      message: t(
                        shown
                            ? 'coach.proof.hideTooltip'
                            : 'coach.proof.tooltip',
                      ),
                      child: CoachPrompt(
                        label: t(
                          shown ? 'coach.proof.hide' : 'coach.proof.show',
                        ),
                        onTap: () => setState(() => shown = !shown),
                      ),
                    ),
                  if (showUndo)
                    CoachPrompt(
                      label: t('coach.undo'),
                      onTap: widget.canUndo ? () => undo(write.id) : null,
                    ),
                ],
              ),
            ],
            if (shown && !write.undone && write.proof.isNotEmpty) ...[
              const SizedBox(height: Cobalt.space3),
              Divider(
                height: 1,
                thickness: Cobalt.borderDivider,
                color: Cobalt.dark.strokeSubtle,
              ),
              for (final proof in write.proof) _line(t, proof),
            ],
          ],
        ),
      ),
    );
  }

  TextStyle _style(Color color, {FontWeight weight = FontWeight.w400}) =>
      cobaltSerif(Cobalt.of(context), size: 13.5, color: color, weight: weight);

  Widget _line(TFn t, LineProof proof) {
    final ink = coachInk(context);
    return Padding(
      padding: const EdgeInsets.only(top: Cobalt.space3),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.only(left: Cobalt.space3),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: Cobalt.hue500.withValues(alpha: 0.65),
              width: 2,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              proof.line.replaceFirst(RegExp(r'^[\s>*+•-]+'), ''),
              style: _style(ink, weight: FontWeight.w600),
            ),
            const SizedBox(height: Cobalt.space1),
            Text(
              t('coach.proof.${proof.from}', {'quote': proof.quote}),
              style: _style(ink.withValues(alpha: 0.68)),
            ),
          ],
        ),
      ),
    );
  }
}
