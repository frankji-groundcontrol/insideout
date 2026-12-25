/// Where a due date stands between the person in charge of a task and whoever
/// can change what it hangs from. Every date is a YYYY-MM-DD day.
class DeadlineAgreement {
  const DeadlineAgreement({
    this.byId,
    this.by = '',
    this.agreed = false,
    this.first,
    this.suggested,
    this.suggestedById,
    this.suggestedBy = '',
    this.note = '',
    this.answer = '',
  });

  /// Who gave the date.
  final String? byId;
  final String by;
  final bool agreed;

  /// The first date both sides agreed on.
  final String? first;
  final String? suggested;
  final String? suggestedById;
  final String suggestedBy;

  /// Why it was last moved, or another date suggested.
  final String note;

  /// What waits for the reader: `agree` to the date, `decide` on the
  /// suggested one, or nothing.
  final String answer;

  static DeadlineAgreement? maybe(Object? j) => j is Map<String, dynamic>
      ? DeadlineAgreement(
          byId: j['byId'] as String?,
          by: (j['by'] as String?) ?? '',
          agreed: (j['agreed'] as bool?) ?? false,
          first: j['first'] as String?,
          suggested: j['suggested'] as String?,
          suggestedById: j['suggestedById'] as String?,
          suggestedBy: (j['suggestedBy'] as String?) ?? '',
          note: (j['note'] as String?) ?? '',
          answer: (j['answer'] as String?) ?? '',
        )
      : null;
}
