// SPEC 4.5, 13.12; F11; DECISIONS `CLOSED-G04`: the return engine.
//
// TWR splits at every external flow and uses r = end / (start + flow) - 1
// (FIN-3-01). Annualised TWR is the CAGR of the return index. XIRR solves the
// dated flows; under one full year the money-weighted result is the period
// return and is never labelled XIRR. Each metric is available or not on its
// own, and Missing is never 0%.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/returns/returns.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

LocalDate _d(int year, int month, int day) => LocalDate(year, month, day);

Money _money(int major) => Money.fromMinor(major * 100, usd);

ReturnFlow _flow(int year, int month, int day, int major) => ReturnFlow(
      date: _d(year, month, day),
      amount: _money(major),
    );

ReturnValuation _valuation(int year, int month, int day, int major) =>
    ReturnValuation(date: _d(year, month, day), value: _money(major));

ReturnsRequest _request({
  required LocalDate start,
  required LocalDate end,
  int? opening,
  int? closing,
  List<ReturnFlow> flows = const <ReturnFlow>[],
  List<ReturnValuation> boundaryValues = const <ReturnValuation>[],
}) =>
    ReturnsRequest(
      start: start,
      end: end,
      currency: usd,
      openingValue: opening == null ? null : _money(opening),
      closingValue: closing == null ? null : _money(closing),
      flows: flows,
      boundaryValues: boundaryValues,
    );

void _expectPoints(ReturnValue value, String points) {
  expect(value.isAvailable, isTrue);
  expect(value, isA<AvailableReturn>());
  final actual = (value as AvailableReturn).percent.value;
  final expected = Decimal.parse(points);
  final difference = (actual - expected).abs();
  expect(
    difference <= Decimal.parse('0.01'),
    isTrue,
    reason: 'expected $points points, got $actual',
  );
}

void _expectMissing(ReturnValue value, ReturnMissingReason reason) {
  expect(value.isAvailable, isFalse);
  expect(value, isA<MissingReturn>());
  expect((value as MissingReturn).reason, reason);
  expect(value.percent, isNull, reason: 'Missing is never 0%');
}

void _expectNotAvailable(ReturnValue value, ReturnNotAvailableReason reason) {
  expect(value.isAvailable, isFalse);
  expect(value, isA<NotAvailableReturn>());
  expect((value as NotAvailableReturn).reason, reason);
  expect(value.percent, isNull, reason: 'Not available is never 0%');
}

void main() {
  group('cumulative TWR', () {
    test('FIN-3-01: a flow at the start of the day uses start + flow', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 100,
          closing: 220,
          flows: <ReturnFlow>[_flow(2025, 1, 1, -100)],
        ),
      );
      _expectPoints(result.cumulativeTwr, '10');
      expect(result.days, 365);
    });

    test('F11-C: deposits without growth give 0%', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 100,
          closing: 200,
          flows: <ReturnFlow>[_flow(2025, 1, 31, -100)],
          boundaryValues: <ReturnValuation>[_valuation(2025, 1, 31, 100)],
        ),
      );
      _expectPoints(result.cumulativeTwr, '0');
    });

    test('F11-B: 100 to 121 over 730 days gives 21% and 10% a year', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2027, 1, 1),
          opening: 100,
          closing: 121,
        ),
      );
      expect(result.days, 730);
      _expectPoints(result.cumulativeTwr, '21');
      _expectPoints(result.annualisedTwr, '10');
      _expectPoints(result.moneyWeighted, '10');
      expect(result.moneyWeightedBasis, MoneyWeightedBasis.xirr);
    });

    test('flows within 0.01 points of the reference calculation', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 10000,
          closing: 12500,
          flows: <ReturnFlow>[
            _flow(2025, 4, 11, -2000),
            _flow(2025, 7, 20, 1000),
          ],
          boundaryValues: <ReturnValuation>[
            _valuation(2025, 4, 11, 11000),
            _valuation(2025, 7, 20, 12400),
          ],
        ),
      );
      _expectPoints(result.cumulativeTwr, '15.0472334683');
      _expectPoints(result.annualisedTwr, '15.0472334683');
      _expectPoints(result.moneyWeighted, '13.6486218804');
    });

    test('two flows on one day are one external flow', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 100,
          closing: 150,
          flows: <ReturnFlow>[
            _flow(2025, 1, 2, -30),
            _flow(2025, 1, 2, -20),
          ],
          boundaryValues: <ReturnValuation>[_valuation(2025, 1, 2, 100)],
        ),
      );
      _expectPoints(result.cumulativeTwr, '0');
    });

    test('an internal flow without a boundary valuation is Missing', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 100,
          closing: 110,
          flows: <ReturnFlow>[_flow(2025, 4, 11, -10)],
        ),
      );
      _expectMissing(result.cumulativeTwr, ReturnMissingReason.flowBoundary);
      _expectMissing(result.annualisedTwr, ReturnMissingReason.flowBoundary);
      _expectPoints(result.moneyWeighted, '0');
    });

    test('a missing opening value is Missing, not zero', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          closing: 110,
        ),
      );
      _expectMissing(result.cumulativeTwr, ReturnMissingReason.openingValue);
      _expectMissing(result.annualisedTwr, ReturnMissingReason.openingValue);
      _expectMissing(result.moneyWeighted, ReturnMissingReason.openingValue);
    });

    test('a missing closing value is Missing, not zero', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 100,
        ),
      );
      _expectMissing(result.cumulativeTwr, ReturnMissingReason.closingValue);
      _expectMissing(result.moneyWeighted, ReturnMissingReason.closingValue);
    });

    test('a zero denominator is not available, not zero', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 0,
          closing: 100,
        ),
      );
      _expectNotAvailable(
        result.cumulativeTwr,
        ReturnNotAvailableReason.zeroDenominator,
      );
    });

    test('a flow on the end date splits at the end boundary', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 100,
          closing: 200,
          flows: <ReturnFlow>[_flow(2026, 1, 1, -100)],
          boundaryValues: <ReturnValuation>[_valuation(2026, 1, 1, 100)],
        ),
      );
      _expectPoints(result.cumulativeTwr, '0');
    });

    test('a same-day period uses the opening and the closing value', () {
      final result = calculateReturns(
        _request(
          start: _d(2026, 1, 2),
          end: _d(2026, 1, 2),
          opening: 100,
          closing: 105,
        ),
      );
      expect(result.days, 0);
      _expectPoints(result.cumulativeTwr, '5');
      _expectNotAvailable(
        result.annualisedTwr,
        ReturnNotAvailableReason.periodUnderOneYear,
      );
      _expectNotAvailable(
        result.moneyWeighted,
        ReturnNotAvailableReason.periodTooShort,
      );
    });
  });

  group('annualised TWR', () {
    test('is not available under one full year', () {
      final result = calculateReturns(
        _request(
          start: _d(2026, 1, 1),
          end: _d(2026, 1, 2),
          opening: 100,
          closing: 101,
        ),
      );
      expect(result.days, 1);
      _expectPoints(result.cumulativeTwr, '1');
      _expectNotAvailable(
        result.annualisedTwr,
        ReturnNotAvailableReason.periodUnderOneYear,
      );
    });

    test('counts the leap day in the period', () {
      final result = calculateReturns(
        _request(
          start: _d(2024, 2, 28),
          end: _d(2025, 2, 28),
          opening: 100,
          closing: 121,
        ),
      );
      expect(result.days, 366);
      _expectPoints(result.cumulativeTwr, '21');
      _expectPoints(result.annualisedTwr, '20.9369971088');
    });

    test('a period across 29 February has two days', () {
      final result = calculateReturns(
        _request(
          start: _d(2024, 2, 28),
          end: _d(2024, 3, 1),
          opening: 100,
          closing: 102,
        ),
      );
      expect(result.days, 2);
      _expectPoints(result.cumulativeTwr, '2');
      _expectNotAvailable(
        result.annualisedTwr,
        ReturnNotAvailableReason.periodUnderOneYear,
      );
    });
  });

  group('money-weighted return', () {
    test('under one full year it is the period return, not XIRR', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 7, 1),
          end: _d(2025, 12, 28),
          opening: 100,
          closing: 110,
        ),
      );
      expect(result.days, 180);
      _expectPoints(result.moneyWeighted, '10');
      expect(result.moneyWeightedBasis, MoneyWeightedBasis.periodReturn);
    });

    test('one day gives the one-day return', () {
      final result = calculateReturns(
        _request(
          start: _d(2026, 1, 1),
          end: _d(2026, 1, 2),
          opening: 100,
          closing: 101,
        ),
      );
      _expectPoints(result.moneyWeighted, '1');
      expect(result.moneyWeightedBasis, MoneyWeightedBasis.periodReturn);
      _expectNotAvailable(
        result.annualisedTwr,
        ReturnNotAvailableReason.periodUnderOneYear,
      );
    });

    test('no root is Not available', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2026, 1, 1),
          opening: 100,
          closing: 0,
        ),
      );
      _expectNotAvailable(
        result.moneyWeighted,
        ReturnNotAvailableReason.noRoot,
      );
    });

    test('two roots are ambiguous and Not available', () {
      final result = calculateReturns(
        _request(
          start: _d(2025, 1, 1),
          end: _d(2027, 1, 1),
          opening: 100,
          closing: 0,
          flows: <ReturnFlow>[
            _flow(2026, 1, 1, 230),
            _flow(2027, 1, 1, -132),
          ],
        ),
      );
      _expectNotAvailable(
        result.moneyWeighted,
        ReturnNotAvailableReason.multipleRoots,
      );
    });
  });

  group('request validation', () {
    test('a flow outside the period is a programmer error', () {
      expect(
        () => calculateReturns(
          _request(
            start: _d(2025, 1, 1),
            end: _d(2026, 1, 1),
            opening: 100,
            closing: 110,
            flows: <ReturnFlow>[_flow(2024, 12, 31, -10)],
          ),
        ),
        throwsArgumentError,
      );
    });

    test('a mixed currency is a programmer error', () {
      expect(
        () => calculateReturns(
          ReturnsRequest(
            start: _d(2025, 1, 1),
            end: _d(2026, 1, 1),
            currency: usd,
            openingValue: _money(100),
            closingValue: Money.fromMinor(11000, Currency.eur),
          ),
        ),
        throwsArgumentError,
      );
    });

    test('a reversed period is a programmer error', () {
      expect(
        () => calculateReturns(
          _request(
            start: _d(2026, 1, 1),
            end: _d(2025, 1, 1),
            opening: 100,
            closing: 110,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('two boundary values on one date are a programmer error', () {
      expect(
        () => calculateReturns(
          _request(
            start: _d(2025, 1, 1),
            end: _d(2026, 1, 1),
            opening: 100,
            closing: 110,
            flows: <ReturnFlow>[_flow(2025, 4, 11, -10)],
            boundaryValues: <ReturnValuation>[
              _valuation(2025, 4, 11, 100),
              _valuation(2025, 4, 11, 101),
            ],
          ),
        ),
        throwsArgumentError,
      );
    });

    test('a boundary value outside the period is a programmer error', () {
      expect(
        () => calculateReturns(
          _request(
            start: _d(2025, 1, 1),
            end: _d(2026, 1, 1),
            opening: 100,
            closing: 110,
            boundaryValues: <ReturnValuation>[_valuation(2024, 12, 31, 100)],
          ),
        ),
        throwsArgumentError,
      );
    });
  });
}
