import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/features/prd/coach_panel.dart';
import 'package:insideout/features/prd/prd_page.dart';
import 'package:insideout/session/appearance.dart';
import 'package:insideout/session/session.dart';
import 'package:insideout/theme/cobalt.dart';
import 'package:insideout/theme/cobalt_theme.dart';
import 'package:provider/provider.dart';

Conversation chat(String id, String title, {String? pendingStage}) =>
    Conversation(
      id: id,
      prdId: 'prd-1',
      stage: 'clarify',
      status: 'active',
      title: title,
      lastMessageAt: '2026-12-01T00:00:00Z',
      pendingStage: pendingStage,
    );

Prd prdAt(
  int minute,
  Map<String, String> sections, {
  String access = 'manage',
  String title = 'Ship a thing',
  String status = 'draft',
  String author = 'u-author',
  String reviewNote = '',
}) => Prd(
  id: 'prd-1',
  workspaceId: 'ws-1',
  authorId: author,
  title: title,
  sections: sections,
  access: access,
  status: status,
  currentRevision: 1,
  reviewNote: reviewNote,
  updatedAt: DateTime.utc(2026, 12, 1, 0, minute).toIso8601String(),
);

/// A PRD with several chats, kept the way the server keeps them. A call named
/// in [gates] waits for its gate; one named in [fails] throws.
class ChatsApi extends ApiClient {
  ChatsApi(this.chats)
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  /// Last used first.
  List<Conversation> chats;
  final empty = <String>{};
  final calls = <String>[];
  final gates = <String, Completer<void>>{};
  final fails = <String, Object>{};
  final saves = <({String? title, Map<String, String>? sections})>[];
  String role = 'admin';
  String access = 'manage';
  String title = 'Ship a thing';
  String status = 'draft';
  String author = 'u-author'; // the page's person is u-me
  String reviewNote = '';
  var sections = <String, String>{};
  var _minute = 0;

  Future<void> _call(String name) async {
    calls.add(name);
    await gates[name]?.future;
    if (fails[name] case final error?) throw error;
  }

  Conversation _find(String id) => chats.firstWhere(
    (c) => c.id == id,
    orElse: () => throw ApiException('gone', status: 404),
  );

  /// Someone, or the coach, changes the stored PRD.
  void write(Map<String, String> next) {
    sections = {...sections, ...next};
    _minute++;
  }

  Prd _prd() => prdAt(
    _minute,
    sections,
    access: access,
    title: title,
    status: status,
    author: author,
    reviewNote: reviewNote,
  );

  @override
  Future<Prd> getPrd(String id) async {
    await _call('getPrd');
    return _prd();
  }

  @override
  Future<Prd> updatePrd(
    String id, {
    String? title,
    Map<String, String>? sections,
  }) async {
    saves.add((title: title, sections: sections));
    await _call('updatePrd');
    this.title = title ?? this.title;
    write(sections ?? const {});
    return _prd();
  }

  @override
  Future<Prd> updatePrdStatus(
    String id,
    String status, [
    String? readAt,
  ]) async {
    await _call('status $status');
    // As the server: a decision about older text is refused.
    if (readAt != null && readAt != _prd().updatedAt) {
      throw ApiException('changed', status: 409, code: 'prd_changed');
    }
    this.status = status;
    write(const {});
    return _prd();
  }

  @override
  Future<Prd> rejectPrd(String id, String reason, [String? readAt]) {
    reviewNote = reason;
    return updatePrdStatus(id, 'rejected', readAt);
  }

  @override
  Future<Map<String, dynamic>> buildFromPrd(String id, String locale) async {
    await _call('build $locale');
    return {
      'tree': {'title': 'The plan'},
    };
  }

  @override
  Future<void> createRevision(String id, {String? note}) =>
      _call('snapshot ${note ?? ''}'.trim());

  @override
  Future<Prd> undoPrdWrite(String conversationId, String writeId) async {
    await _call('undo');
    write({'background': 'before the coach'});
    return _prd();
  }

  @override
  Future<Conversation?> conversationForPrd(String prdId) async {
    await _call('current');
    return chats.firstOrNull;
  }

  @override
  Future<List<Conversation>> listConversations(
    String prdId, {
    String search = '',
  }) async {
    await _call(search.isEmpty ? 'list' : 'list $search');
    return [
      for (final c in chats)
        if (c.title.toLowerCase().contains(search.toLowerCase())) c,
    ];
  }

  @override
  Future<Conversation> newConversation(String prdId, String locale) async {
    await _call('new');
    final made = chat('new', '');
    empty.add(made.id);
    chats = [made, ...chats];
    return made;
  }

  @override
  Future<Conversation> getConversation(String id) async {
    final found = _find(id);
    await _call('get $id');
    return found;
  }

  @override
  Future<Conversation> renameConversation(String id, String title) async {
    await _call('rename $id');
    final named = chat(id, title);
    chats = [for (final c in chats) c.id == id ? named : c];
    return named;
  }

  @override
  Future<void> deleteConversation(String id) async {
    await _call('delete $id');
    chats = chats.where((c) => c.id != id).toList();
  }

  @override
  Future<Conversation> confirmConversationStage(String id, String stage) async {
    await _call('confirm $id');
    return _find(id).copyWith(stage: stage, pendingStage: null);
  }

  @override
  Future<List<ChatMessage>> listMessages(String conversationId) async {
    _find(conversationId);
    await _call('messages $conversationId');
    if (empty.contains(conversationId)) return const [];
    return [
      ChatMessage(id: '1', role: 'user', content: 'asked in $conversationId'),
    ];
  }

  @override
  Future<Workspace> getWorkspace(String id) async => Workspace.fromJson({
    'id': id,
    'title': 'WS',
    'description': '',
    'code': 'CODE12',
    'status': 'active',
    'memberCount': 2,
    'myRole': role,
    'createdAt': '2026-01-01T00:00:00Z',
  });
}

/// The PRD page in its real providers, with the coach's window open.
Future<void> pumpPrdPage(
  WidgetTester tester,
  ChatsApi api, {
  Size size = const Size(1400, 900),
  String locale = 'en-US',
  bool openCoach = true,
  String? section,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/prd/prd-1${section == null ? '' : '?section=$section'}',
    routes: [
      GoRoute(
        path: '/prd/:id',
        builder: (_, s) => PrdPage(
          id: s.pathParameters['id']!,
          section: s.uri.queryParameters['section'],
        ),
      ),
      GoRoute(
        path: '/workspace/:id',
        builder: (_, _) => const Text('the workspace'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => Session()
            ..ready = true
            ..user = UserProfile(
              id: 'u-me',
              email: 'me@example.com',
              username: 'me',
              bio: '',
              keywords: const [],
            )
            ..api = api,
        ),
        ChangeNotifierProvider(
          create: (_) =>
              Appearance(store: MemorySettingsStore(), locale: locale),
        ),
        ChangeNotifierProvider(create: (_) => LoopFocus()),
      ],
      child: MaterialApp.router(
        theme: cobaltTheme(Cobalt.light, brightness: Brightness.light),
        routerConfig: router,
      ),
    ),
  );
  await settle(tester);
  // Beside a PRD that is still an idea it opens by itself.
  if (!openCoach || find.byTooltip('Close the coach').evaluate().isNotEmpty) {
    return;
  }
  await tester.tap(find.byIcon(Icons.chat_bubble));
  await settle(tester);
}

/// Not pumpAndSettle: a focused composer's caret, and a loader waiting for a
/// gate, never settle.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapTip(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await settle(tester);
}

/// The coach as the page wired it; the tests speak for it.
CoachPanel coach(WidgetTester tester) =>
    tester.widget<CoachPanel>(find.byType(CoachPanel, skipOffstage: false));
