import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/cobalt.dart';
import 'coach_chat.dart';
import 'coach_column.dart';
import 'coach_finding.dart' show coachSeverities;

/// What the worker last told about a reading of the PRD.
enum ReviewState { started, done, failed }

/// The reviewer's open findings on one PRD.
class CoachReview extends ChangeNotifier {
  CoachReview(this._api, this._prdId);

  CoachReview.of(BuildContext context, String prdId)
    : this(context.read<Session>().api, prdId);

  final ApiClient _api;
  final String _prdId;
  List<ReviewFinding> open = const [];
  ReviewState? state;
  bool _gone = false;

  /// The one the coach was asked to mend. It stays open until the reply is
  /// there: a message can still be refused or stopped.
  ReviewFinding? fixing;

  /// A review that cannot be read shows nothing: the chat goes on without it.
  Future<void> load() => _take(_api.prdCoaching(_prdId));

  /// Takes the worker's "review" message.
  void hear(Map<String, dynamic> m) {
    state = ReviewState.values.asNameMap()[m['state']];
    notifyListeners();
    if (state == ReviewState.done) load();
  }

  /// The coach's turn is over; [done] when it answered to the end.
  Future<void> settle({required bool done}) {
    final mended = fixing;
    fixing = null;
    if (state != ReviewState.started) state = null; // old news
    // A changed section may settle a finding too.
    return done && mended != null ? answer(mended, 'fixing') : load();
  }

  /// Records the person's decision: "fixing" or "kept".
  Future<void> answer(ReviewFinding finding, String status) {
    open = [...open.where((f) => f.id != finding.id)];
    notifyListeners();
    return _take(_api.answerFinding(_prdId, finding.id, status));
  }

  Future<void> _take(Future<PrdCoaching> coming) async {
    try {
      open = (await coming).findings;
    } catch (_) {
      return;
    }
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// The reviewer's findings above the composer: one line, which opens the most
/// important one with what the person can do about it. One at a time: a list of
/// faults is not read. It stands outside the transcript, where a reader who has
/// not scrolled down would miss it.
class CoachReviewCard extends StatefulWidget {
  const CoachReviewCard({
    super.key,
    required this.review,
    required this.maxHeight,
    this.onFix,
  });

  final CoachReview review;

  /// Of a finding's text; a longer one scrolls.
  final double maxHeight;

  /// Sends the coach this text; null while it is busy.
  final Future<void> Function(String text)? onFix;

  @override
  State<CoachReviewCard> createState() => _CoachReviewCardState();
}

class _CoachReviewCardState extends State<CoachReviewCard> {
  bool shown = false;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return ListenableBuilder(
      listenable: widget.review,
      builder: (context, _) {
        final open = widget.review.open;
        if (widget.onFix == null) return const SizedBox.shrink();
        final line = switch (widget.review.state) {
          ReviewState.started => 'coach.doing.review',
          ReviewState.done when open.isEmpty => 'coach.review.clean',
          ReviewState.failed when open.isEmpty => 'coach.review.failed',
          _ => null,
        };
        if (line != null) return CoachLine(t(line));
        if (open.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CoachLine(
              t('coach.review.left', {'n': open.length}),
              label: t(shown ? 'coach.review.hide' : 'coach.review.show'),
              onTap: () => setState(() => shown = !shown),
            ),
            if (shown)
              Padding(
                padding: const EdgeInsets.all(Cobalt.space6),
                child: _finding(t, open.first),
              ),
          ],
        );
      },
    );
  }

  Widget _finding(TFn t, ReviewFinding finding) {
    final section = t('prd.sections.${finding.section}');
    final suggestion = finding.suggestion.isEmpty
        ? null
        : t('coach.finding.suggestion', {'text': finding.suggestion});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A long text scrolls; the buttons below it stay in sight.
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.maxHeight),
          child: SingleChildScrollView(
            key: ValueKey(finding.id), // the next one starts at its top
            child: CoachQuote(
              text: finding.issue,
              role: [
                section,
                if (coachSeverities.contains(finding.severity))
                  t('coach.finding.severity.${finding.severity}'),
              ].join(' / '),
              note: suggestion,
            ),
          ),
        ),
        Wrap(
          spacing: Cobalt.space3,
          runSpacing: Cobalt.space3,
          children: [
            CoachPrompt(
              label: t('coach.review.fix'),
              onTap: () {
                widget.review.fixing = finding;
                widget.onFix!(t('coach.review.ask', {'section': section}));
              },
            ),
            CoachPrompt(
              label: t('coach.review.keep'),
              onTap: () => widget.review.answer(finding, 'kept'),
            ),
          ],
        ),
      ],
    );
  }
}
