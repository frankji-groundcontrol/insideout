import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/client.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/chrome/loop_focus.dart';
import 'package:insideout/session/dock_start.dart';
import 'package:insideout/session/session.dart';

class _Api extends ApiClient {
  _Api(this.workspaces)
    : super(
        baseUrl: 'http://127.0.0.1:9/api/v1',
        readAccess: () async => null,
        readRefresh: () async => null,
        writeTokens: (a, r) async {},
        clearTokens: () async {},
      );

  final List<String> workspaces;

  @override
  Future<List<Workspace>> listWorkspaces() async => [
    for (final id in workspaces)
      Workspace(
        id: id,
        title: id,
        description: '',
        code: '',
        status: '',
        memberCount: 1,
        myRole: 'owner',
        createdAt: '',
      ),
  ];

  @override
  Future<List<Project>> listProjects(String workspaceId) async => [
    _project('closed', 'none'),
    _project('$workspaceId-project', 'view'),
  ];

  @override
  Future<List<WorkspacePrd>> listWorkspacePrds(String workspaceId) async => [
    WorkspacePrd(
      id: '$workspaceId-prd',
      title: 'D',
      status: 'draft',
      authorName: '',
      updatedAt: '',
    ),
  ];
}

Project _project(String id, String access) => Project(
  id: id,
  workspaceId: 'w',
  title: id,
  description: '',
  status: 'active',
  repoUrl: '',
  createdAt: '',
  flagged: false,
  access: access,
);

void main() {
  Future<LoopFocus> start(List<String> workspaces, {String? seen}) async {
    final focus = LoopFocus();
    if (seen != null) focus.rememberWorkspace(seen);
    final session = Session()..api = _Api(workspaces);
    session.user = UserProfile(
      id: 'u1',
      email: 'a@b.c',
      username: 'u',
      bio: '',
      keywords: const [],
    );
    DockStart(session, focus);
    await pumpEventQueue();
    return focus;
  }

  test('the dock leads to the latest work right after a load', () async {
    final focus = await start(['ws1', 'ws2']);
    expect(focus.workspaceId, 'ws1');
    expect(focus.projectId, 'ws1-project', reason: 'not the closed one');
    expect(focus.prdId, 'ws1-prd');
    expect(focus.nothingYet, isFalse);
  });

  test('what a page already named stays', () async {
    final focus = await start(['ws1', 'ws2'], seen: 'ws2');
    expect(focus.workspaceId, 'ws2');
    expect(focus.projectId, 'ws2-project');
  });

  test('without a workspace the dock has nowhere to lead', () async {
    final focus = await start([]);
    expect(focus.nothingYet, isTrue);
    focus.rememberWorkspace('new');
    expect(focus.nothingYet, isFalse);
  });
}
