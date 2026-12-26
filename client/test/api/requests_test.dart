import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/requests.dart';

void main() {
  test('workspace update and delete use /workspaces/{id}', () {
    final patch = patchWorkspace(
      'ws1',
      title: 'T',
      description: 'D',
      coverUrl: null,
    );
    expect(patch.method, 'PATCH');
    expect(patch.path, '/workspaces/ws1');
    // rv5-PARA-09: an absent coverUrl keeps the stored cover; null clears it.
    expect(patch.body, {'title': 'T', 'description': 'D'});
    final del = deleteWorkspace('ws1');
    expect(del.method, 'DELETE');
    expect(del.path, '/workspaces/ws1');
    expect(del.body, isNull);
  });

  test('member role and remove use /workspaces/{id}/members/{userId}', () {
    final role = patchMemberRole('ws1', 'u2', 'admin');
    expect(role.method, 'PATCH');
    expect(role.path, '/workspaces/ws1/members/u2');
    expect(role.body, {'role': 'admin'});
    final remove = deleteMember('ws1', 'u2');
    expect(remove.method, 'DELETE');
    expect(remove.path, '/workspaces/ws1/members/u2');
  });

  test('idea patch and delete use /ideas/{id}', () {
    final patch = patchIdea('i1', title: 'Idea', content: 'Body');
    expect(patch.method, 'PATCH');
    expect(patch.path, '/ideas/i1');
    expect(patch.body, {'title': 'Idea', 'content': 'Body'});
    expect(deleteIdea('i1').method, 'DELETE');
    expect(deleteIdea('i1').path, '/ideas/i1');
  });

  test('project and update patch/delete use /projects/{id}, /updates/{id}', () {
    final patch = patchProject(
      'p1',
      title: 'P',
      description: 'd',
      status: 'active',
      ownerId: 'u1',
    );
    expect(patch.method, 'PATCH');
    expect(patch.path, '/projects/p1');
    expect(patch.body, {
      'title': 'P',
      'description': 'd',
      'status': 'active',
      'ownerId': 'u1',
    });
    expect(deleteProject('p1').path, '/projects/p1');
    expect(deleteProject('p1').method, 'DELETE');
    final edit = patchProjectUpdate('up1', 'revised');
    expect(edit.method, 'PATCH');
    expect(edit.path, '/updates/up1');
    expect(edit.body, {'content': 'revised'});
    expect(deleteProjectUpdate('up1').method, 'DELETE');
    expect(deleteProjectUpdate('up1').path, '/updates/up1');
  });

  test('roadmap update, move, delete and expand use /roadmap/{id} routes', () {
    final patch = patchRoadmapNode('n1', title: 'N', status: 'done');
    expect(patch.method, 'PATCH');
    expect(patch.path, '/roadmap/n1');
    expect(patch.body, {'title': 'N', 'status': 'done'});
    expect(patchRoadmapNode('n1', title: 'N', base: {'title': 'O'}).body, {
      'title': 'N',
      'base': {'title': 'O'},
    });
    final move = moveRoadmapNode('n1', parentId: null, position: 2);
    expect(move.method, 'POST');
    expect(move.path, '/roadmap/n1/move');
    expect(move.body, {'parentId': null, 'position': 2});
    expect(getRoadmapBranch('n1').method, 'GET');
    expect(getRoadmapBranch('n1').path, '/roadmap/n1/branch');
    expect(deleteRoadmapNode('n1').method, 'DELETE');
    expect(deleteRoadmapNode('n1').path, '/roadmap/n1');
    expect(deleteRoadmapNode('n1', force: true).path, '/roadmap/n1?force=true');
    expect(expandRoadmapNode('n1').method, 'POST');
    expect(expandRoadmapNode('n1').path, '/roadmap/n1/expand');
    expect(expandRoadmapNode('n1').body, isEmpty);
    expect(expandRoadmapNode('n1', 'en-US').body, {'locale': 'en-US'});
    // A model may need minutes; the usual limit cut it off after 15 seconds.
    for (final call in [
      expandRoadmapNode('n1'),
      postPrdBuild('prd1', 'en-US'),
    ]) {
      expect(call.timeout, const Duration(minutes: 5));
    }
    expect(getIdea('i1').timeout, isNull);
    final confirm = confirmExpandRoadmapNode('n1', [
      {'title': 'T', 'description': ''},
    ]);
    expect(confirm.method, 'POST');
    expect(confirm.path, '/roadmap/n1/expand/confirm');
    expect(confirm.body, {
      'children': [
        {'title': 'T', 'description': ''},
      ],
    });
  });

  test('GET idea and conversation use /ideas/{id}, /conversations/{id}', () {
    expect(getIdea('i1').method, 'GET');
    expect(getIdea('i1').path, '/ideas/i1');
    expect(getIdea('i1').body, isNull);
    expect(getConversation('c1').method, 'GET');
    expect(getConversation('c1').path, '/conversations/c1');
  });

  test('a restore names the revision in its path', () {
    final call = postRestoreRevision('prd1', 3);
    expect(call.method, 'POST');
    expect(call.path, '/prds/prd1/revisions/3/restore');
    expect(call.body, isNull);
  });

  test('revision snapshot omits body unless a note is set', () {
    final bare = postPrdRevision('prd1');
    expect(bare.method, 'POST');
    expect(bare.path, '/prds/prd1/revisions');
    expect(bare.body, isNull);
    expect(postPrdRevision('prd1', note: 'before review').body, {
      'note': 'before review',
    });
  });

  test('roadmap create sends parentId only for a child', () {
    final root = postRoadmapNode('p1', 'Ship');
    expect(root.method, 'POST');
    expect(root.path, '/projects/p1/roadmap');
    expect(root.body, {'title': 'Ship'});
    expect(postRoadmapNode('p1', 'Task', parentId: 'n1').body, {
      'title': 'Task',
      'parentId': 'n1',
    });
  });

  test('PRD status and build-from-PRD draft', () {
    final status = postPrdStatus('prd1', 'approved');
    expect(status.method, 'POST');
    expect(status.path, '/prds/prd1/status');
    expect(status.body, {'status': 'approved'});
    expect(postPrdStatus('prd1', 'approved', 'T').body, {
      'status': 'approved',
      'updatedAt': 'T',
    });
    expect(postPrdRejection('prd1', 'No numbers', 'T').body, {
      'status': 'rejected',
      'reason': 'No numbers',
      'updatedAt': 'T',
    });
    expect(postPrdMove('prd1', null).body, {'projectId': null});
    expect(deletePrd('prd1').method, 'DELETE');
    final draft = postPrdBuild('prd1', 'en-US');
    expect(draft.method, 'POST');
    expect(draft.path, '/prds/prd1/build?locale=en-US');
    expect(draft.body, isNull);
  });

  test('build-from-PRD confirm sends the drafted tree', () {
    const tree = {
      'title': 'MVP',
      'children': [
        {'title': 'Scope'},
      ],
    };
    final first = postPrdBuildConfirm('prd1', tree);
    expect(first.method, 'POST');
    expect(first.path, '/prds/prd1/build/confirm');
    expect(first.body, {'tree': tree});
    final replace = postPrdBuildConfirm('prd1', tree, expectedCount: 4);
    expect(replace.body, {'tree': tree, 'expectedCount': 4});
    // rv5 row 1.5: force only rides when the person accepted the loss.
    final forced = postPrdBuildConfirm(
      'prd1',
      tree,
      expectedCount: 4,
      force: true,
    );
    expect(forced.body, {'tree': tree, 'expectedCount': 4, 'force': true});
  });
}
