class UserProfile {
  UserProfile({
    required this.id,
    required this.email,
    required this.username,
    required this.bio,
    required this.keywords,
    this.avatarUrl,
    this.accessToken,
    this.refreshToken,
    this.systemRole,
    this.mailAlerts = true,
  });

  final String id;
  final String email;
  final String username;
  final String bio;
  final List<String> keywords;
  final String? avatarUrl;
  final String? accessToken;
  final String? refreshToken;
  final String? systemRole;

  /// An email when something urgent waits unread.
  final bool mailAlerts;

  bool get isAdmin => systemRole == 'admin';

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
    id: j['id'] as String,
    email: j['email'] as String,
    username: j['username'] as String,
    bio: (j['bio'] as String?) ?? '',
    keywords: ((j['keywords'] as List?) ?? const []).cast<String>(),
    avatarUrl: j['avatarUrl'] as String?,
    accessToken: j['accessToken'] as String?,
    refreshToken: j['refreshToken'] as String?,
    systemRole: j['systemRole'] as String?,
    mailAlerts: (j['mailAlerts'] as bool?) ?? true,
  );
}

class Workspace {
  Workspace({
    required this.id,
    required this.title,
    required this.description,
    required this.code,
    required this.status,
    required this.memberCount,
    required this.myRole,
    required this.createdAt,
    this.canEdit = false,
    this.canDelete = false,
    this.timeZone = 'UTC',
  });

  final String id;
  final String title;
  final String description;
  final String code;
  final String status;
  final int memberCount;
  final String myRole;
  final String createdAt;

  /// Where a due day ends, an IANA name.
  final String timeZone;

  /// What the server lets the viewer do (rv5-FE-05): the creator or an admin
  /// edits; only the creator deletes.
  final bool canEdit;
  final bool canDelete;

  /// The viewer's role as the pages name it: only the owner deletes.
  String get roleKey => canDelete ? 'owner' : myRole;

  factory Workspace.fromJson(Map<String, dynamic> j) => Workspace(
    id: j['id'] as String,
    title: j['title'] as String,
    description: (j['description'] as String?) ?? '',
    code: j['code'] as String,
    status: j['status'] as String,
    memberCount: (j['memberCount'] as num?)?.toInt() ?? 0,
    myRole: j['myRole'] as String,
    createdAt: j['createdAt'] as String,
    timeZone: (j['timeZone'] as String?) ?? 'UTC',
    canEdit: j['canEdit'] == true,
    canDelete: j['canDelete'] == true,
  );
}

class WorkspaceMember {
  WorkspaceMember({
    required this.userId,
    required this.username,
    required this.email,
    required this.role,
    this.isOwner = false,
    this.taskCount = 0,
  });

  final String userId;
  final String username;
  final String email;
  final String role;

  /// The one owner of the workspace; their role is admin.
  final bool isOwner;

  /// The tasks they own here, which lose their owner when they go. Only an
  /// admin gets other people's.
  final int taskCount;

  /// The role as the pages name it.
  String get roleKey => isOwner ? 'owner' : role;

  factory WorkspaceMember.fromJson(Map<String, dynamic> j) => WorkspaceMember(
    userId: j['userId'] as String,
    username: j['username'] as String,
    email: j['email'] as String,
    role: j['role'] as String,
    isOwner: j['isOwner'] == true,
    taskCount: (j['taskCount'] as num?)?.toInt() ?? 0,
  );
}
