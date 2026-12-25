import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/models.dart';
import 'package:insideout/features/prd/prd_editors.dart';

Prd _prd(int minute, Map<String, String> sections) => Prd.fromJson({
  'id': 'p1',
  'workspaceId': 'w1',
  'title': 'T',
  'status': 'draft',
  'sections': sections,
  'currentRevision': 1,
  'createdAt': '2026-12-25T00:00:00Z',
  'updatedAt': '2026-12-25T00:0$minute:00Z',
});

void main() {
  test('drafts appear, edits stay, and a save sends only the edits', () {
    expect(PrdEditors().holdsEdits(), isFalse, reason: 'nothing loaded yet');
    final e = PrdEditors()
      ..show(_prd(0, {'goals': 'old g', 'users': 'old u', 'risks': 'old r'}));
    expect(e.holdsEdits(), isFalse);
    e.sections['risks']!.text = 'typing';
    expect(e.holdsEdits(), isTrue);

    // Two drafts land before the first is read back: both must show.
    expect(
      e.show(_prd(2, {'goals': 'new g', 'users': 'new u', 'risks': 'new r'})),
      isTrue,
    );
    expect(e.sections['goals']!.text, 'new g');
    expect(e.sections['users']!.text, 'new u');
    expect(e.sections['risks']!.text, 'typing');
    expect(e.edited, {'risks': 'typing'});

    // The answer to an earlier read arrives last.
    expect(e.show(_prd(1, {'goals': 'new g', 'users': 'old u'})), isFalse);
    expect(e.sections['users']!.text, 'new u');

    // Their save comes back: nothing is left to send.
    e.show(_prd(3, {'goals': 'new g', 'users': 'new u', 'risks': 'typing'}));
    expect(e.edited, isEmpty);
    e.sections['goals']!.clear();
    expect(e.edited, {'goals': ''}, reason: 'emptying a section is an edit');
    e.dispose();
  });
}
