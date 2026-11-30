// P4-09 (SPEC 4.3, 9.5): the Expected view of shares from work.
//
// A slot today or later in the next 12 months shows. A confirmed date does
// not show and does not stay unvested. A missing price gives Missing, never
// zero. The fixture is the X49 reference: 20 shares a vest and $197.47 a
// share, so one vest is $3,949.40.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/wealth/equity_expected.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = LocalDate(2026, 11, 3);
  final slots = <LocalDate>[
    LocalDate(2026, 8, 15),
    LocalDate(2026, 11, 15),
    LocalDate(2027, 2, 15),
    LocalDate(2027, 5, 15),
    LocalDate(2027, 8, 15),
  ];
  const shares = '20';
  final quantity = Decimal.parse(shares);
  final price = Money.fromMinor(19747, Currency.usd);

  test('the next 12 months show, and a confirmed date does not', () {
    final events = expectedEquityEvents(
      slots: slots,
      confirmedDates: <String>{'2026-08-15'},
      today: today,
      sharesPerEvent: quantity,
    );

    expect(events.map((ExpectedEquityEvent e) => e.date.toString()), <String>[
      '2026-11-15',
      '2027-02-15',
      '2027-05-15',
      '2027-08-15',
    ]);
    expect(events.first.shares, quantity);
  });

  test('a past slot without a confirmation is not an upcoming event', () {
    final events = expectedEquityEvents(
      slots: slots,
      confirmedDates: const <String>{},
      today: today,
      sharesPerEvent: quantity,
    );

    expect(
      events.any((ExpectedEquityEvent e) => e.date == LocalDate(2026, 8, 15)),
      isFalse,
    );
  });

  test('an unconfirmed slot past the horizon is not in the list', () {
    final events = expectedEquityEvents(
      slots: slots,
      confirmedDates: const <String>{},
      today: today,
      sharesPerEvent: quantity,
      months: 6,
    );

    expect(
      events.map((ExpectedEquityEvent e) => e.date.toString()),
      <String>['2026-11-15', '2027-02-15'],
    );
  });

  test('unvested shares count every unconfirmed slot', () {
    final unvested = unvestedShares(
      slots: slots,
      confirmedDates: <String>{'2026-08-15'},
      sharesPerEvent: quantity,
    );

    expect(unvested, Decimal.parse('80'));
  });

  test('one vest at todays price is 3,949.40', () {
    final value = expectedEquityValue(shares: quantity, price: price);

    expect(value, Money.fromMinor(394940, Currency.usd));
  });

  test('a missing price is Missing, never zero', () {
    expect(
      expectedEquityValue(shares: quantity, price: null),
      isNull,
    );
    expect(
      expectedEquityTotal(shares: <Decimal>[quantity], price: null),
      isNull,
    );
  });

  test('the total adds the Expected events', () {
    final total = expectedEquityTotal(
      shares: <Decimal>[
        quantity,
        quantity,
        quantity,
        quantity,
      ],
      price: price,
    );

    expect(total, Money.fromMinor(1579760, Currency.usd));
  });

  test('an empty list at a known price is zero', () {
    expect(
      expectedEquityTotal(shares: const <Decimal>[], price: price),
      Money.zero(Currency.usd),
    );
  });

  test('a passed slot without an event needs one confirmation', () {
    expect(
      confirmationDates(
        slots: slots,
        eventDates: const <String>{},
        today: today,
      ),
      <LocalDate>[LocalDate(2026, 8, 15)],
    );
  });

  test('a slot with any event row needs no confirmation', () {
    expect(
      confirmationDates(
        slots: slots,
        eventDates: <String>{'2026-08-15'},
        today: today,
      ),
      isEmpty,
    );
  });

  test('today is not a passed date', () {
    expect(
      confirmationDates(
        slots: <LocalDate>[today, LocalDate(2026, 11, 4)],
        eventDates: const <String>{},
        today: today,
      ),
      isEmpty,
    );
  });
}
