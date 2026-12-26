import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/auth/remember_me_row.dart';

import '../../theme/_block_test_helpers.dart';

void main() {
  testWidgets('Remember me announces one label and the checkbox state', (
    tester,
  ) async {
    bool? next;
    await tester.pumpWidget(
      host(
        RememberMeRow(
          value: true,
          label: 'Remember me',
          onChanged: (value) => next = value,
        ),
      ),
    );
    final checkbox = find.text('Remember me');
    expect(
      tester.getSemantics(checkbox),
      isSemantics(
        label: 'Remember me',
        hasCheckedState: true,
        isChecked: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(checkbox);
    expect(next, isFalse);
  });
}
