import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/features/profile/invitation_ledger.dart';

import '../../theme/_block_test_helpers.dart';

void main() {
  testWidgets('expired, used and revoked invitations cannot be revoked', (
    tester,
  ) async {
    final expired = DateTime.now().toUtc().subtract(const Duration(days: 1));
    final active = DateTime.now().toUtc().add(const Duration(days: 1));
    final rows = [
      for (final name in ['old', 'used', 'revoked', 'open'])
        {
          'email': '$name@example.com',
          'expiresAt': (name == 'open' ? active : expired).toIso8601String(),
          if (name == 'used') 'usedAt': '2020-01-01T00:00:00Z',
          if (name == 'revoked') 'revokedAt': '2020-01-01T00:00:00Z',
        },
    ];
    String? revoked;
    await tester.pumpWidget(
      host(
        SizedBox(
          width: 260,
          child: InvitationLedger(
            invitations: rows,
            busy: false,
            onRevoke: (inv) => revoked = inv['email'],
          ),
        ),
      ),
    );
    for (final status in ['EXPIRED', 'USED', 'REVOKED', 'OPEN']) {
      expect(find.text(status), findsOneWidget);
    }
    final material = MaterialLocalizations.of(
      tester.element(find.text('OPEN')),
    );
    final date = material.formatCompactDate(active.toLocal());
    expect(find.textContaining(date), findsOneWidget);
    await tester.tap(find.byTooltip('Revoke'));
    expect(revoked, 'open@example.com');
  });

  testWidgets('an admin can reach and revoke the eleventh invitation', (
    tester,
  ) async {
    String? revoked;
    await tester.pumpWidget(
      host(
        SingleChildScrollView(
          child: InvitationLedger(
            invitations: [
              for (var i = 1; i <= 11; i++) {'email': 'user$i@example.com'},
            ],
            busy: false,
            onRevoke: (inv) => revoked = inv['email'],
          ),
        ),
      ),
    );
    expect(find.text('user11@example.com'), findsNothing);
    await tester.ensureVisible(find.text('Show more'));
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('user11@example.com'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
    final last = find.byTooltip('Revoke').last;
    await tester.ensureVisible(last);
    await tester.tap(last);
    expect(revoked, 'user11@example.com');
  });
}
