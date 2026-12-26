class Conversation {
  Conversation({
    required this.id,
    this.prdId = '',
    this.projectId = '',
    required this.stage,
    required this.status,
    this.pendingStage,
    this.criticSkipped,
    this.criticRounds = 0,
    this.pendingResolutions = const [],
    this.title = '',
    this.lastMessageAt = '',
    this.match = '',
    this.seesImages = false,
  });

  final String id;

  /// What the chat is about: a PRD, or a project's plan. The other is empty.
  final String prdId;
  final String projectId;

  bool get aboutPlan => projectId.isNotEmpty;
  String get aboutId => aboutPlan ? projectId : prdId;

  final String stage;
  final String status;

  /// The person's own name for the chat, else its first message, else empty.
  final String title;
  final String lastMessageAt;

  /// Set by a search only: the text around the word found, or empty.
  final String match;

  /// Whether the coach can look at pictures here.
  final bool seesImages;

  /// Why a critic pass did not run (contention, critic-output-failure), when
  /// one was skipped; [criticRounds] is how many did. A skip opens the finalize
  /// gate, so the confirm card says so (rv4-AIDEV-02).
  final String? criticSkipped;
  final int criticRounds;

  /// The finding resolutions the coach parked: confirming the stage applies
  /// them, so the confirm card lists them (rv4-AIDEV-03).
  final List<PendingResolution> pendingResolutions;

  /// The coach's stage proposal, parked by the server until the member
  /// confirms it (POST /conversations/{id}/stage). It only reaches the
  /// client while the conversation view carries it.
  final String? pendingStage;

  /// A proposal clear is not a proposal keep: [pendingStage] takes a
  /// sentinel so `copyWith(pendingStage: null)` really clears it.
  static const _unset = Object();

  Conversation copyWith({String? stage, Object? pendingStage = _unset}) =>
      Conversation(
        id: id,
        prdId: prdId,
        projectId: projectId,
        stage: stage ?? this.stage,
        status: status,
        pendingStage: pendingStage == _unset
            ? this.pendingStage
            : pendingStage as String?,
        criticSkipped: criticSkipped,
        criticRounds: criticRounds,
        pendingResolutions: pendingResolutions,
        title: title,
        lastMessageAt: lastMessageAt,
        seesImages: seesImages,
      );

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
    id: j['id'] as String,
    prdId: j['prdId'] as String? ?? '',
    projectId: j['projectId'] as String? ?? '',
    stage: j['stage'] as String,
    status: j['status'] as String,
    pendingStage: j['pendingStage'] as String?,
    criticSkipped: j['criticSkipped'] as String?,
    criticRounds: (j['criticRounds'] as num?)?.toInt() ?? 0,
    pendingResolutions: [
      for (final r in (j['pendingResolutions'] as List?) ?? const [])
        PendingResolution.fromJson(r as Map<String, dynamic>),
    ],
    title: j['title'] as String? ?? '',
    lastMessageAt: j['lastMessageAt'] as String? ?? '',
    match: j['match'] as String? ?? '',
    seesImages: j['seesImages'] as bool? ?? false,
  );
}

/// One resolve_finding request the coach parked, joined to its finding.
/// [status] (resolved | overridden) is what Confirm will set.
class PendingResolution {
  PendingResolution({
    required this.section,
    required this.severity,
    required this.issue,
    required this.status,
  });

  final String section;
  final String severity;
  final String issue;
  final String status;

  factory PendingResolution.fromJson(Map<String, dynamic> j) =>
      PendingResolution(
        section: j['section'] as String? ?? '',
        severity: j['severity'] as String? ?? '',
        issue: j['issue'] as String? ?? '',
        status: j['status'] as String? ?? '',
      );
}

/// Another PRD the coach read for a reply, with the title it had then.
class MessageSource {
  const MessageSource({required this.id, required this.title});

  final String id;
  final String title;

  factory MessageSource.fromJson(Map<String, dynamic> j) =>
      MessageSource(id: j['id'] as String, title: j['title'] as String? ?? '');
}

/// One section the coach wrote in a reply; [undone] once the person took it back.
class PrdWrite {
  const PrdWrite({
    required this.id,
    required this.section,
    this.undone = false,
    this.proof = const [],
  });

  final String id;
  final String section;
  final bool undone;

  /// What its plain lines rest on.
  final List<LineProof> proof;

  factory PrdWrite.fromJson(Map<String, dynamic> j) => PrdWrite(
    id: j['id'] as String,
    section: j['section'] as String,
    undone: j['undone'] as bool? ?? false,
    proof: [
      for (final p in j['proof'] as List? ?? const [])
        LineProof.fromJson(p as Map<String, dynamic>),
    ],
  );
}

/// A line the coach wrote and the words that carry it. [from] is "you" for the
/// person's own message, "prd" for the PRD's text before, "page" for a web page.
class LineProof {
  const LineProof({
    required this.line,
    required this.quote,
    required this.from,
  });

  final String line;
  final String quote;
  final String from;

  factory LineProof.fromJson(Map<String, dynamic> j) => LineProof(
    line: j['line'] as String,
    quote: j['quote'] as String,
    from: j['from'] as String,
  );
}

/// A picture the person sent, by the id its bytes are fetched with.
class MessageImage {
  const MessageImage({
    required this.id,
    required this.width,
    required this.height,
  });

  final String id;
  final int width;
  final int height;

  factory MessageImage.fromJson(Map<String, dynamic> j) => MessageImage(
    id: j['id'] as String,
    width: (j['width'] as num).toInt(),
    height: (j['height'] as num).toInt(),
  );

  Map<String, Object?> toJson() => {'id': id, 'width': width, 'height': height};
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.sources = const [],
    this.changes = const [],
    this.images = const [],
  });

  final String id;
  final String role;
  final String content;
  final List<MessageSource> sources;
  final List<PrdWrite> changes;
  final List<MessageImage> images;

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String,
    role: j['role'] as String,
    content: j['content'] as String,
    sources: [
      for (final s in j['sources'] as List? ?? const [])
        MessageSource.fromJson(Map<String, dynamic>.from(s as Map)),
    ],
    changes: [
      for (final c in j['changes'] as List? ?? const [])
        PrdWrite.fromJson(Map<String, dynamic>.from(c as Map)),
    ],
    images: [
      for (final i in j['images'] as List? ?? const [])
        MessageImage.fromJson(Map<String, dynamic>.from(i as Map)),
    ],
  );
}
