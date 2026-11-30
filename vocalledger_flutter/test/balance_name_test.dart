import 'package:flutter_test/flutter_test.dart';
import 'package:vocalledger_flutter/api.dart';

void main() {
  test('recognises balance questions', () {
    expect(balanceName('How much does Kamala owe?'), 'Kamala');
    expect(balanceName('how much does kamala owe me'), 'Kamala');
    expect(balanceName('What does Maya owe you?'), 'Maya');
    expect(balanceName('Kamala owes me 1500 for vegetables'), isNull);
  });
}