// SPEC 4.1, 4.9, 12: the dated price or exchange rate that a total uses.
//
// A rate uses the item's date; with no rate for that date it uses the nearest
// earlier rate and marks the result Estimated. A price older than the last
// market close is an old price (Estimated). A missing input stays Missing: it
// is never zero. A later rate or price is never used for an earlier date.

import 'package:contour/core/dates.dart';
import 'package:contour/domain/prices/market_inputs.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

DatedMarketValue rate(int month, int day, String value) => DatedMarketValue(
      date: LocalDate(2026, month, day),
      value: Decimal.parse(value),
    );

void main() {
  group('a rate for a total', () {
    test('a rate on the item date is real', () {
      final selected = selectRate(
        <DatedMarketValue>[rate(10, 13, '1.05')],
        LocalDate(2026, 10, 13),
      );

      expect(selected.state, MarketInputState.real);
      expect(selected.value, Decimal.parse('1.05'));
      expect(selected.date, LocalDate(2026, 10, 13));
    });

    test('the nearest earlier rate is estimated and keeps its date', () {
      final selected = selectRate(
        <DatedMarketValue>[
          rate(10, 2, '1.04'),
          rate(10, 9, '1.05'),
          rate(10, 13, '1.06'),
        ],
        LocalDate(2026, 10, 11),
      );

      expect(selected.state, MarketInputState.estimated);
      expect(selected.value, Decimal.parse('1.05'));
      expect(selected.date, LocalDate(2026, 10, 9));
    });

    test('no rate on or before the date is Missing, not zero', () {
      final selected = selectRate(
        <DatedMarketValue>[rate(10, 14, '1.05')],
        LocalDate(2026, 10, 13),
      );

      expect(selected.state, MarketInputState.missing);
      expect(selected.value, isNull);
      expect(selected.date, isNull);
      expect(selected.isMissing, isTrue);
    });

    test('a later rate is never used for an earlier date', () {
      final selected = selectRate(
        <DatedMarketValue>[rate(10, 15, '2')],
        LocalDate(2026, 10, 13),
      );

      expect(selected.isMissing, isTrue);
    });

    test('two rates on one date: the last written wins', () {
      final selected = selectRate(
        <DatedMarketValue>[
          rate(10, 13, '1.05'),
          rate(10, 13, '1.07'),
        ],
        LocalDate(2026, 10, 13),
      );

      expect(selected.value, Decimal.parse('1.07'));
    });

    test('a zero or negative rate is rejected', () {
      expect(
        () => DatedMarketValue(
          date: LocalDate(2026, 10, 13),
          value: Decimal.zero,
        ),
        throwsArgumentError,
      );
      expect(
        () => DatedMarketValue(
          date: LocalDate(2026, 10, 13),
          value: Decimal.parse('-1'),
        ),
        throwsArgumentError,
      );
    });
  });

  group('a price for a total', () {
    final lastClose = LocalDate(2026, 10, 10);

    test('a price at the last close is real', () {
      final selected = selectPrice(
        <DatedMarketValue>[rate(10, 10, '104.50')],
        asOf: LocalDate(2026, 10, 13),
        lastClose: lastClose,
      );

      expect(selected.state, MarketInputState.real);
      expect(selected.value, Decimal.parse('104.50'));
    });

    test('a price newer than the last close is real', () {
      final selected = selectPrice(
        <DatedMarketValue>[rate(10, 12, '105.00')],
        asOf: LocalDate(2026, 10, 13),
        lastClose: lastClose,
      );

      expect(selected.state, MarketInputState.real);
    });

    test('a price older than the last close is Estimated', () {
      final selected = selectPrice(
        <DatedMarketValue>[rate(10, 8, '103.10')],
        asOf: LocalDate(2026, 10, 13),
        lastClose: lastClose,
      );

      expect(selected.state, MarketInputState.estimated);
      expect(selected.value, Decimal.parse('103.10'));
      expect(selected.date, LocalDate(2026, 10, 8));
    });

    test('a future price is ignored and stays Missing', () {
      final selected = selectPrice(
        <DatedMarketValue>[rate(10, 14, '106.00')],
        asOf: LocalDate(2026, 10, 13),
        lastClose: lastClose,
      );

      expect(selected.isMissing, isTrue);
      expect(selected.value, isNull);
    });
  });
}
