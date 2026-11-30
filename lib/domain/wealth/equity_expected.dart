// P4-09 (SPEC 4.3, 9.5; DECISIONS `CLOSED-G09-EXPECTED`): the Expected view
// of shares from work.
//
// A scheduled vest or share purchase is Expected until a confirmation records
// it. This module turns the schedule slots into the events the screen shows,
// values them at today's price and never counts a confirmed date twice. A
// missing price gives Missing, never zero. Pure Dart: no clock, no database.
library;

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';

/// One Expected vest or share purchase.
final class ExpectedEquityEvent {
  const ExpectedEquityEvent({required this.date, required this.shares});

  final LocalDate date;
  final Decimal shares;
}

/// The Expected events in the next [months] months.
///
/// A slot today or later counts; a date with a confirmation does not. A slot
/// in the past without a confirmation stays out of the screen list: it is an
/// Inbox item, not an upcoming event (F13 step 1).
List<ExpectedEquityEvent> expectedEquityEvents({
  required List<LocalDate> slots,
  required Set<String> confirmedDates,
  required LocalDate today,
  required Decimal sharesPerEvent,
  int months = 12,
}) {
  final end = LocalDate(
    today.year + (today.month - 1 + months) ~/ 12,
    (today.month - 1 + months) % 12 + 1,
    today.day <= 28 ? today.day : 28,
  );
  return <ExpectedEquityEvent>[
    for (final slot in slots)
      if (slot.compareTo(today) >= 0 &&
          slot.compareTo(end) <= 0 &&
          !confirmedDates.contains(slot.toString()))
        ExpectedEquityEvent(date: slot, shares: sharesPerEvent),
  ];
}

/// The passed schedule slots that need one confirmation item.
///
/// A slot with an event row already has its item: an Expected row, a
/// confirmation or a skip. A repeated generation therefore returns nothing
/// (F13-B). Today is not passed, so it stays in the Expected list.
List<LocalDate> confirmationDates({
  required List<LocalDate> slots,
  required Set<String> eventDates,
  required LocalDate today,
}) {
  return <LocalDate>[
    for (final slot in slots)
      if (slot.compareTo(today) < 0 && !eventDates.contains(slot.toString()))
        slot,
  ];
}

/// The shares that are not yet confirmed, over every schedule slot.
///
/// A passed slot without a confirmation stays unvested: a date alone never
/// makes shares owned (F13-A).
Decimal unvestedShares({
  required List<LocalDate> slots,
  required Set<String> confirmedDates,
  required Decimal sharesPerEvent,
}) {
  var total = Decimal.zero;
  for (final slot in slots) {
    if (!confirmedDates.contains(slot.toString())) {
      total += sharesPerEvent;
    }
  }
  return total;
}

/// The value of [shares] at [price], or null when the price is Missing.
Money? expectedEquityValue({required Decimal shares, required Money? price}) {
  if (price == null) {
    return null;
  }
  return price.times(shares);
}

/// The total value of the Expected events, or null when any is Missing.
Money? expectedEquityTotal({
  required List<Decimal> shares,
  required Money? price,
}) {
  if (shares.isEmpty) {
    return price == null ? null : Money.zero(price.currency);
  }
  final one = expectedEquityValue(shares: shares.first, price: price);
  if (one == null) {
    return null;
  }
  var total = one;
  for (final quantity in shares.skip(1)) {
    final value = expectedEquityValue(shares: quantity, price: price);
    if (value == null) {
      return null;
    }
    total = total + value;
  }
  return total;
}
