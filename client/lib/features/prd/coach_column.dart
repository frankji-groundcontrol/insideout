import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../../widgets/pressable_block.dart';

/// The Coach is the one place the serif face is allowed, and it sits on
/// a slab that is dark in BOTH themes — `hue950` on the light ground, the
/// neutral `surfaceSunken` in dark. These three helpers keep that slab and its
/// ink resolved in one place so the sans never leaks in.
bool coachIsDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

Color coachSlab(BuildContext context) =>
    coachIsDark(context) ? Cobalt.of(context).surfaceSunken : Cobalt.hue950;

Color coachInk(BuildContext context) =>
    coachIsDark(context) ? Cobalt.of(context).fgPrimary : Cobalt.darkType;

/// The speaker under a coach quote in the reader's language (FE-10); a role
/// the table does not know stays as the server sent it.
String coachRoleLabel(TFn t, String role) =>
    role == 'user' || role == 'assistant' ? t('coach.role.$role') : role;

/// A review finding as a pull-quote. Serif, w600, 1.35.
class CoachQuote extends StatelessWidget {
  const CoachQuote({
    super.key,
    required this.text,
    required this.role,
    this.note,
  });

  final String text;
  final String role;

  /// A smaller line under the role, e.g. a critic finding's suggestion.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final ink = coachInk(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '“$text”',
            style: cobaltSerif(
              palette,
              size: 17.5,
              color: ink,
              weight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          const SizedBox(height: Cobalt.space2),
          Text(
            role,
            style: cobaltSerif(
              palette,
              size: 12,
              color: ink.withValues(alpha: 0.6),
              weight: FontWeight.w600,
            ),
          ),
          if (note != null) ...[
            const SizedBox(height: Cobalt.space2),
            Text(
              note!,
              style: cobaltSerif(
                palette,
                size: 14,
                color: ink.withValues(alpha: 0.85),
                weight: FontWeight.w400,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A suggested prompt on the block grammar — a raised block that casts and
/// presses, replacing the Material `ActionChip` ripple.
class CoachPrompt extends StatelessWidget {
  const CoachPrompt({super.key, required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final chip = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space3,
        vertical: Cobalt.space2,
      ),
      decoration: BoxDecoration(
        color: palette.surfaceRaised,
        border: Border.all(
          color: palette.strokeSubtle,
          width: Cobalt.borderContainer,
        ),
      ),
      child: Text(
        label,
        style: cobaltSerif(palette, size: 14, weight: FontWeight.w600),
      ),
    );
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: PressableBlock(onTap: onTap, child: chip),
    );
  }
}

/// Tone strip for the Coach column. Same grammar as `BlockBanner` — full
/// width, 4px tone edge, 14px text — but the ground is the slab itself and the
/// accent is chosen to read on it, which `BlockBanner` cannot do.
class CoachNotice extends StatelessWidget {
  const CoachNotice({super.key, required this.message, required this.accent});

  final String message;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: Cobalt.space3,
        vertical: Cobalt.space2,
      ),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: accent, width: 4)),
      ),
      child: Text(
        message,
        style: cobaltSerif(palette, size: 14, color: coachInk(context)),
      ),
    );
  }
}

/// The confirmed stage of a conversation with the server's coach.
class CoachStage extends StatelessWidget {
  const CoachStage({super.key, required this.stage});

  final String stage;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Cobalt.space4,
      0,
      Cobalt.space4,
      Cobalt.space2,
    ),
    child: Text(
      context.watch<Appearance>().t('coach.stage.$stage'),
      style: cobaltSerif(
        Cobalt.of(context),
        size: 14,
        color: coachInk(context),
        weight: FontWeight.w600,
      ),
    ),
  );
}
