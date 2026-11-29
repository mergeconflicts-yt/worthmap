// SPEC 4.4: cash you can use and available until [date].
//
// Both numbers are pure arithmetic over Money. A Missing part stays Missing:
// unknown is never zero (SPEC 4.3).
library;

import '../../core/money.dart';

/// SPEC 4.4: the sum of the balances of accounts marked "cash you can use".
///
/// [balances] holds one entry per cash account; null is a Missing balance.
/// An empty list is a real zero (no cash account is recorded). Any Missing
/// balance makes the total Missing.
Money? cashYouCanUse(Iterable<Money?> balances, {required Currency currency}) {
  var total = Money.fromMinor(0, currency);
  for (final balance in balances) {
    if (balance == null) {
      return null;
    }
    if (balance.currency != currency) {
      throw ArgumentError.value(
        balance.currency.code,
        'balances',
        'Must use the cash currency',
      );
    }
    total = total + balance;
  }
  return total;
}

/// SPEC 4.4: Available until [date] = cash you can use less due before the
/// next income. Either part Missing makes the result Missing.
Money? availableUntil({
  required Money? cashYouCanUse,
  required Money? dueBeforeIncome,
}) {
  if (cashYouCanUse == null || dueBeforeIncome == null) {
    return null;
  }
  if (cashYouCanUse.currency != dueBeforeIncome.currency) {
    throw ArgumentError.value(
      dueBeforeIncome.currency.code,
      'dueBeforeIncome',
      'Must use the cash currency',
    );
  }
  return cashYouCanUse - dueBeforeIncome;
}
