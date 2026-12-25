/// What the browser coach keeps about a PRD for this person: what they told it,
/// and the reviewer's open findings.
class PrdCoaching {
  const PrdCoaching({this.facts = const [], this.findings = const []});

  final List<PrdFact> facts;
  final List<ReviewFinding> findings;

  factory PrdCoaching.fromJson(Map<String, dynamic> j) => PrdCoaching(
    facts: [
      for (final f in j['facts'] as List? ?? const [])
        PrdFact.fromJson(Map<String, dynamic>.from(f as Map)),
    ],
    findings: [
      for (final f in j['findings'] as List? ?? const [])
        ReviewFinding.fromJson(Map<String, dynamic>.from(f as Map)),
    ],
  );
}

class PrdFact {
  const PrdFact({required this.kind, required this.topic, required this.text});

  /// "said" or "unknown"; the others are the coach's own bookkeeping.
  final String kind;
  final String topic;
  final String text;

  factory PrdFact.fromJson(Map<String, dynamic> j) => PrdFact(
    kind: j['kind'] as String,
    topic: j['topic'] as String,
    text: j['text'] as String,
  );
}

class ReviewFinding {
  const ReviewFinding({
    required this.id,
    required this.section,
    required this.severity,
    required this.issue,
    this.quote = '',
    this.suggestion = '',
  });

  final String id;
  final String section;
  final String severity;
  final String issue;
  final String quote;
  final String suggestion;

  factory ReviewFinding.fromJson(Map<String, dynamic> j) => ReviewFinding(
    id: j['id'] as String,
    section: j['section'] as String,
    severity: j['severity'] as String,
    issue: j['issue'] as String,
    quote: j['quote'] as String? ?? '',
    suggestion: j['suggestion'] as String? ?? '',
  );
}
