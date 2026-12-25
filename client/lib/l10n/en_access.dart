// English: who can open a page, and the workspace's owner.
const enAccess = <String, String>{
  'access.title': 'Access',
  'access.of': 'Access: {title}',
  'access.open': 'Everyone in the workspace can view this page.',
  'access.restricted': 'Only the people below can open this page.',
  'access.inherited':
      'Follows the page above it, which only the people below can open.',
  'access.restrict': 'Only named people',
  'access.unrestrict': 'Follow the page above',
  'access.unrestrictProject': 'Open to the workspace',
  'access.restrictHint':
      'It then stops following the page above. People named there stay.',
  'access.restrictHintProject':
      'People already named stay. Everyone else loses sight of it.',
  'access.badge': 'Restricted',
  'access.level.view': 'Can view',
  'access.level.edit': 'Can edit',
  'access.level.manage': 'Can manage',
  'access.scope.below': 'This page and below',
  'access.scope.only': 'This page only',
  'access.levelOf': 'Level for {name}',
  'access.scopeOf': 'Reach for {name}',
  'access.remove': 'Stop sharing with {name}',
  'access.add': 'Add someone',
  'access.addAction': 'Add',
  'access.addPick': 'Choose a person',
  'access.reason.workspace_owner': 'Workspace owner',
  'access.reason.workspace_manager': 'Workspace manager',
  'access.reason.project_owner': 'Project owner',
  'access.reason.author': 'Author',
  'access.reason.in_charge': 'In charge of {title}',
  'access.reason.grant': 'Shared here',
  'access.reason.from': 'Through {title}',
  'access.withheldTitle': 'You cannot open this project',
  'access.withheldBody':
      'You can open the tasks in it that are yours or shared with you. Its owner or a workspace manager can let you in.',
  'access.withheldCard': 'Shared in part',
  'access.readOnly':
      'You can read this page. Ask its author to let you edit it.',
  'roadmap.restrictedTask': 'Restricted task',
  'error.restrictedTasks':
      'This branch holds tasks you cannot open. Ask a workspace manager to delete it.',
  'workspace.role.owner': 'Owner',
  'workspace.leave': 'Leave the workspace',
  'workspace.handOver': 'Make owner',
  'workspace.makeManager': 'Make manager',
  'workspace.makeMember': 'Make member',
  'workspace.handOverConfirm':
      '{name} becomes the owner of this workspace, and the only one who can delete it. You stay a manager.',
};
