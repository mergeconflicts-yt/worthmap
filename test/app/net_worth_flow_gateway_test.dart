// SPEC 4.2, 4.7; P4-BRIDGE-RULES: the bridge flow classification.
import 'package:contour/app/net_worth_flow_gateway.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('spending is money out and income is money in', () {
    expect(classifyNetWorthFlow('expense', -1000).externalMinor, -1000);
    expect(classifyNetWorthFlow('expense', -1000).transferMinor, 0);
    expect(classifyNetWorthFlow('income', 2000).externalMinor, 2000);
    expect(classifyNetWorthFlow('refund', 500).externalMinor, 500);
    expect(classifyNetWorthFlow('fee', -200).externalMinor, -200);
  });

  test('transfers, loan money and sale proceeds are not kept', () {
    for (final kind in <String>['transfer', 'loanIn', 'saleProceeds']) {
      final totals = classifyNetWorthFlow(kind, 3000);
      expect(totals.externalMinor, 0, reason: kind);
      expect(totals.transferMinor, 3000, reason: kind);
    }
  });

  test('a card charge is external and its repayment is a transfer', () {
    expect(classifyNetWorthFlow('expense', -1240).externalMinor, -1240);
    expect(classifyNetWorthFlow('transfer', 1240).transferMinor, 1240);
  });
}
