import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/coach_agent/agent_worker.dart';
import 'package:insideout/coach_agent/picture_input.dart';
import 'package:insideout/features/prd/coach_side.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/block_chrome.dart';
import 'package:provider/provider.dart';

/// A picture that decodes, one pixel large.
final onePixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9'
  'awAAAABJRU5ErkJggg==',
);

/// Keeps the pictures the way the server does: i1, i2 and so on.
class FakeApi extends ApiClient {
  FakeApi()
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  @override
  Future<({String token, String expiresAt})> agentToken() async =>
      (token: 'short', expiresAt: '2027-01-01T00:00:00Z');

  /// The reviewer's open findings, and what the person decided on them.
  List<ReviewFinding> findings = const [];
  final answers = <String>[];

  @override
  Future<PrdCoaching> prdCoaching(String prdId) async =>
      PrdCoaching(findings: findings);

  @override
  Future<PrdCoaching> answerFinding(
    String prdId,
    String findingId,
    String status,
  ) async {
    answers.add('$findingId $status');
    findings = [...findings.where((f) => f.id != findingId)];
    return PrdCoaching(findings: findings);
  }

  int uploads = 0;
  final loads = <String>[];

  /// Holds the uploads back, or refuses them.
  Completer<void>? gate;
  Object? refusal;

  @override
  Future<MessageImage> uploadChatImage(String chat, Uint8List jpeg) async {
    await gate?.future;
    if (refusal case final refusal?) throw refusal;
    return MessageImage(id: 'i${++uploads}', width: 160, height: 120);
  }

  @override
  Future<Uint8List> chatImage(String chat, String imageId) async {
    loads.add(imageId);
    if (refusal case final refusal?) throw refusal;
    return onePixel;
  }
}

/// Stands where the browser's picker, paste and drop are.
class FakePictures implements PictureInput {
  FakePictures({required this.accepts, required this.onPictures});

  final bool Function([Offset? at]) accepts;
  final void Function(List<PictureReader> chosen) onPictures;
  int picks = 0;
  bool closed = false;

  @override
  void pick() => picks++;

  @override
  void close() => closed = true;
}

/// Stands where the browser's worker is; the test speaks for the agent.
class FakeWorker implements AgentWorker {
  final sent = <Map<String, Object?>>[];
  late void Function(Map<String, dynamic>) say;
  late void Function() breakDown;
  bool closed = false;

  /// The texts of the messages it was given.
  List<Object?> get prompts => [
    for (final m in sent)
      if (m['type'] == 'prompt') m['text'],
  ];

  @override
  void send(Map<String, Object?> message) => sent.add(message);

  @override
  void close() => closed = true;
}

/// The page around the browser's coach: it owns the transcript. [stored] is
/// what the server would answer when the transcript is read again; null keeps
/// what is on screen, as a failed read does.
class AgentPage {
  AgentPage({
    this.shown = const [],
    this.stored,
    this.beforeSend,
    this.undo,
    this.seesImages = true,
    this.attaches = true,
  });

  final bool seesImages;
  final bool attaches;
  final api = FakeApi();
  late FakePictures pictures;

  List<ChatMessage> shown;
  List<ChatMessage>? stored;
  Future<bool> Function()? beforeSend;
  Future<void> Function(String writeId)? undo;

  void Function(int n)? onFindings;

  final workers = <FakeWorker>[];
  final drafted = <String>[];
  final busy = <bool>[];

  FakeWorker get worker => workers.last;

  Widget _side(StateSetter setState) => CoachSide(
    conversation: Conversation(
      id: 'c1',
      prdId: 'p1',
      stage: 'clarify',
      status: 'active',
      seesImages: seesImages,
    ),
    messages: shown,
    classic: () => const Text('CLASSIC'),
    onPrdDrafted: () async => drafted.add('PRD'),
    onMessage: (m) => setState(() => shown = [...shown, m]),
    onMessageDropped: (m) =>
        setState(() => shown = shown.where((x) => !identical(x, m)).toList()),
    onTurnDone: () async => setState(() => shown = stored ?? shown),
    onBeforeSend: beforeSend,
    onBusy: busy.add,
    onUndoWrite: undo,
    onFindings: (n) => onFindings?.call(n),
    openPictures: attaches
        ? ({required accepts, required onPictures}) =>
              pictures = FakePictures(accepts: accepts, onPictures: onPictures)
        : null,
    openWorker: ({required onMessage, required onBroken}) {
      final w = FakeWorker()
        ..say = onMessage
        ..breakDown = onBroken;
      workers.add(w);
      return w;
    },
  );

  /// Shows the panel, still loading unless [ready].
  Future<void> open(
    WidgetTester tester, {
    String locale = 'en-US',
    String? user,
    bool ready = true,
    Size size = const Size(700, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => Session()
              ..api = api
              ..user = user == null
                  ? null
                  : UserProfile(
                      id: user,
                      email: 'a@b.c',
                      username: user,
                      bio: '',
                      keywords: const [],
                    ),
          ),
          ChangeNotifierProvider(
            create: (_) =>
                Appearance(store: MemorySettingsStore(), locale: locale),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: StatefulBuilder(builder: (_, s) => _side(s))),
        ),
      ),
    );
    if (ready) worker.say({'type': 'ready'});
    await tester.pumpAndSettle();
  }

  /// The person chooses [count] pictures.
  Future<void> attach(WidgetTester tester, [int count = 1]) async {
    pictures.onPictures([for (var i = 0; i < count; i++) () async => onePixel]);
    await tester.pumpAndSettle();
  }

  /// The agent says [messages], one after the other.
  Future<void> say(
    WidgetTester tester,
    List<Map<String, dynamic>> messages,
  ) async {
    messages.forEach(worker.say);
    await tester.pumpAndSettle();
  }
}

ChatMessage chat(String role, String content, {List<PrdWrite>? changes}) =>
    ChatMessage(
      id: '$role-$content',
      role: role,
      content: content,
      changes: changes ?? const [],
    );

/// Leaves the page, whatever is on it.
Future<void> leave(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

Future<void> typeAndSend(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byTooltip('Send'));
  await tester.pumpAndSettle();
}

TextEditingController composer(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!;

bool sendAllowed(WidgetTester tester) =>
    tester
        .widget<BlockIconButton>(
          find.widgetWithIcon(BlockIconButton, Icons.send),
        )
        .onPressed !=
    null;
