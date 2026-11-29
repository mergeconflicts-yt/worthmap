// SPEC 4.4: cash you can use and available until [date].
//
// Appendix A: Checking $6,450 + Savings $15,000 = $21,450; less $2,415 due
// before 1 Nov = $19,035.

import 'package:contour/core/money.dart';
import 'package:contour/domain/numbers/available_until.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

Money dollars(int whole) => Money.fromMinor(whole * 100, usd);

void main() {
  test('cash you can use adds the cash accounts', () {
    final total = cashYouCanUse(
      <Money?>[dollars(6450), dollars(15000)],
      currency: usd,
    );
    expect(total, dollars(21450));
  });

  test('a cash account without a balance makes the total Missing', () {
    expect(
      cashYouCanUse(<Money?>[dollars(6450), null], currency: usd),
      isNull,
    );
  });

  test('no cash account is a real zero', () {
    expect(cashYouCanUse(const <Money?>[], currency: usd), dollars(0));
  });

  test('available until is cash less due', () {
    expect(
      availableUntil(
        cashYouCanUse: dollars(21450),
        dueBeforeIncome: dollars(2415),
      ),
      dollars(19035),
    );
  });

  test('a Missing part makes available Missing, never zero', () {
    expect(
      availableUntil(cashYouCanUse: null, dueBeforeIncome: dollars(2415)),
      isNull,
    );
    expect(
      availableUntil(cashYouCanUse: dollars(21450), dueBeforeIncome: null),
      isNull,
    );
  });

  test('due above cash gives a negative available', () {
    expect(
      availableUntil(
        cashYouCanUse: dollars(400),
        dueBeforeIncome: dollars(500),
      ),
      dollars(-100),
    );
  });

  test('cash in another currency is a programmer error', () {
    expect(
      () => availableUntil(
        cashYouCanUse: dollars(100),
        dueBeforeIncome: Money.fromMinor(100, Currency.eur),
      ),
      throwsArgumentError,
    );
  });
}
