// SPEC 9.4; DECISIONS `CLOSED-G03`; F12-A to F12-C: position observations.
//
// A repeat of the same source is one checkpoint; an observation never carries
// cost; the latest checkpoint per security wins.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/position_observation.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

PositionObservation observation({
  required String id,
  String? source,
  String? quantity,
  int? value,
  int month = 10,
  int day = 13,
  String security = 'NVDA',
}) =>
    PositionObservation(
      id: id,
      accountId: 'brokerage',
      securityId: security,
      date: LocalDate(2026, month, day),
      currency: usd,
      quantity: quantity == null ? null : Decimal.parse(quantity),
      value: value == null ? null : Money.fromMinor(value * 100, usd),
      sourceIdentityId: source,
    );

void main() {
  test('a repeated source identity is one observation', () {
    final kept = dedupeObservations(<PositionObservation>[
      observation(id: 'a', source: 'statement-12-oct', quantity: '158'),
      observation(id: 'b', source: 'statement-12-oct', quantity: '158'),
      observation(id: 'c', source: 'statement-13-oct', quantity: '160'),
    ]);
    expect(<String>[for (final item in kept) item.id], <String>['a', 'c']);
  });

  test('an observation without a source is always kept', () {
    final kept = dedupeObservations(<PositionObservation>[
      observation(id: 'a', quantity: '1'),
      observation(id: 'b', quantity: '1'),
    ]);
    expect(kept, hasLength(2));
  });

  test('a negative quantity is a programmer error', () {
    expect(
      () => dedupeObservations(<PositionObservation>[
        observation(id: 'a', quantity: '-1'),
      ]),
      throwsArgumentError,
    );
  });

  test('a value in another currency is a programmer error', () {
    expect(
      () => dedupeObservations(<PositionObservation>[
        PositionObservation(
          id: 'a',
          accountId: 'brokerage',
          securityId: 'NVDA',
          date: LocalDate(2026, 10, 13),
          currency: usd,
          value: Money.fromMinor(100, Currency.eur),
        ),
      ]),
      throwsArgumentError,
    );
  });

  test('the latest observation per security wins', () {
    final latest = latestPerSecurity(<PositionObservation>[
      observation(id: 'a', quantity: '150', month: 9, day: 30),
      observation(id: 'b', quantity: '158', month: 10, day: 12),
      observation(id: 'c', quantity: '20', security: 'VTI'),
    ]);
    final bySecurity = <String, PositionObservation>{
      for (final item in latest) item.securityId: item,
    };
    expect(bySecurity['NVDA']!.id, 'b');
    expect(bySecurity['VTI']!.id, 'c');
  });

  test('observed positions carry no cost basis', () {
    final positions = observedPositions(<PositionObservation>[
      observation(id: 'a', quantity: '158', value: 31200),
    ]);
    expect(positions.single.quantity, Decimal.parse('158'));
    expect(positions.single.value, Money.fromMinor(3120000, usd));
    // ObservedPosition has no cost field: nothing to assert beyond the type.
    expect(positions.single.date, LocalDate(2026, 10, 13));
  });

  test('a quantity without a value keeps the value Missing', () {
    final positions = observedPositions(<PositionObservation>[
      observation(id: 'a', quantity: '158'),
    ]);
    expect(positions.single.value, isNull);
  });
}
