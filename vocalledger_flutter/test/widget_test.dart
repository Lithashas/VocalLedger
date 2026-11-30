import 'package:flutter_test/flutter_test.dart';
import 'package:vocalledger_flutter/main.dart';
import 'package:vocalledger_flutter/screens/splash_screen.dart';

void main() {
  testWidgets('shows the logo, then the ledger chat', (tester) async {
    await tester.pumpWidget(const VocalLedgerApp());
    expect(find.bySemanticsLabel('VocalLedger'), findsOneWidget);
    expect(find.text('CHAT'), findsNothing);

    await tester.pump(SplashScreen.hold);
    await tester.pumpAndSettle();

    expect(find.text('CHAT'), findsOneWidget);
    expect(find.text('Tap to start'), findsOneWidget);
    expect(find.textContaining('Hi! Tell me about a sale'), findsOneWidget);
  });
}
