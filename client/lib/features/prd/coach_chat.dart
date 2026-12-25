import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../api/errors_l10n.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import 'coach_column.dart';
import 'coach_composer.dart';
import 'coach_suggestions.dart';

/// The countdown of a Coach back-off, shared by both coaches.
mixin CoachBackoff<T extends StatefulWidget> on State<T> {
  int retry = 0;
  Timer? _retryTimer;

  void startRetry(int seconds) {
    _retryTimer?.cancel();
    setState(() => retry = seconds);
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (retry <= 1) {
        timer.cancel();
        setState(() => retry = 0);
      } else {
        setState(() => retry -= 1);
      }
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }
}

/// What went wrong with the last send, and the countdown until the next.
class CoachNotices extends StatelessWidget {
  const CoachNotices({super.key, required this.error, required this.retry});

  final Object? error;
  final int retry;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final err = error;
    // The daily limit speaks for itself: "retry shortly" would be wrong.
    final daily = retry > 3600;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Cobalt.space6),
      child: Column(
        children: [
          if (err != null && !daily) ...[
            // Not the countdown: it would be read out every second.
            Semantics(
              liveRegion: true,
              child: CoachNotice(
                message: localizedError(err, t),
                accent: Cobalt.hue200,
              ),
            ),
            const SizedBox(height: Cobalt.space3),
          ],
          if (retry > 0) ...[
            Semantics(
              liveRegion: daily, // it changes by the hour
              child: CoachNotice(
                message: coachBackoffMessage(err, retry, t),
                accent: Cobalt.warnAmber,
              ),
            ),
            const SizedBox(height: Cobalt.space3),
          ],
        ],
      ),
    );
  }
}

/// The composer at the foot of the column; a null [onSend] blocks sending, a null [onAttach] attaching.
class CoachComposerBar extends StatelessWidget {
  const CoachComposerBar({
    super.key,
    required this.controller,
    required this.onSend,
    this.onAttach,
  });

  final TextEditingController controller;
  final VoidCallback? onSend;
  final VoidCallback? onAttach;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Cobalt.space4,
        Cobalt.space2,
        Cobalt.space4,
        Cobalt.space4,
      ),
      child: CoachComposer(
        controller: controller,
        hint: t('coach.placeholder'),
        sendTooltip: t('coach.send'),
        onSend: onSend,
        attachTooltip: t('coach.attach'),
        onAttach: onAttach,
      ),
    );
  }
}

/// Tells a screen reader that a reply has ended; the growing text stays silent.
void announceReply(BuildContext context) => unawaited(
  SemanticsService.sendAnnouncement(
    View.of(context),
    context.read<Appearance>().t('coach.replied'),
    Directionality.of(context),
  ),
);

/// What a chat with the browser's coach is about, with the introduction and the
/// suggested first messages that fit.
enum CoachAbout {
  prd('coach.agentIntro', 'clarify'),
  plan('coach.planIntro', 'plan'),
  task('coach.taskIntro', 'task');

  const CoachAbout(this.intro, this.suggestions);

  final String intro;
  final String suggestions;
}

/// What the browser's coach says before its first reply, with suggestions.
class CoachIntro extends StatelessWidget {
  const CoachIntro({
    super.key,
    required this.onPick,
    this.about = CoachAbout.prd,
  });

  final void Function(String text)? onPick;
  final CoachAbout about;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return Column(
      children: [
        CoachLine(l10n.t(about.intro)),
        const SizedBox(height: Cobalt.space4),
        CoachSuggestions(
          suggestions: l10n.suggestions(about.suggestions),
          onPick: onPick,
        ),
      ],
    );
  }
}

/// A line of the panel's own, in the coach's voice but not a quote of it, with
/// an optional block to act on it.
class CoachLine extends StatelessWidget {
  const CoachLine(this.text, {super.key, this.label, this.onTap});

  final String text;
  final String? label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Cobalt.space6),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: cobaltSerif(
                Cobalt.of(context),
                size: 16,
                color: coachInk(context),
              ),
            ),
          ),
        ),
        if (label != null) CoachPrompt(label: label!, onTap: onTap),
      ],
    ),
  );
}
