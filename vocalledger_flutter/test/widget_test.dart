import 'package:flutter_test/flutter_test.dart';
import 'package:vocalledger_flutter/main.dart';

void main() {
  testWidgets('opens on the ledger chat', (tester) async {
    await tester.pumpWidget(const VocalLedgerApp());
    expect(find.text('VocalLedger'), findsOneWidget);
    expect(find.text('Ledger chat'), findsOneWidget);
    expect(
      find.text('Hi! Tell me about a sale, expense, or money owed.'),
      findsWidgets,
    );
  });
}
