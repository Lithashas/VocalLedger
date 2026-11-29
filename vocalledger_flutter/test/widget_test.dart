import 'package:flutter_test/flutter_test.dart';
import 'package:vocalledger_flutter/main.dart';
import 'package:vocalledger_flutter/screens/splash_screen.dart';

void main() {
  testWidgets('shows the logo, then the ledger chat', (tester) async {
    await tester.pumpWidget(const VocalLedgerApp());
    expect(find.bySemanticsLabel('VocalLedger'), findsOneWidget);
    expect(find.text('Ledger chat'), findsNothing);

    await tester.pump(SplashScreen.hold);
    await tester.pumpAndSettle();

    expect(find.text('Ledger chat'), findsOneWidget);
    expect(
      find.text('Hi! Tell me about a sale, expense, or money owed.'),
      findsWidgets,
    );
  });
}
