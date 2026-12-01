// X44 (SPEC 4.5, 9.4; SCREENS X44; flow F11): the facts of one holding.
//
// The lots, the origin of the shares and the price series are derived from
// the authored transactions and the local quotes. A missing price is Missing,
// never zero. Appendix A: NVDA 158 shares from work at $197.47.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/domain/investments/holding_detail.dart';
import 'package:contour/domain/investments/position.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

Money dollars(int whole) => Money.fromMinor(whole * 100, usd);

Decimal amount(String value) => Decimal.parse(value);

InvestmentTransaction transaction({
  required InvestmentTransactionType type,
  required int day,
  String quantity = '1',
  String? price,
  int? amountMinor,
  int fees = 0,
  int month = 8,
  int year = 2026,
  String security = 'NVDA',
}) =>
    InvestmentTransaction(
      id: '$type-$day',
      type: type,
      date: LocalDate(year, month, day),
      accountId: 'brokerage',
      securityId: security,
      quantity: amount(quantity),
      currency: usd,
      price: price == null ? null : amount(price),
      amount: amountMinor == null ? null : Money.fromMinor(amountMinor, usd),
      fees: fees == 0 ? null : Money.fromMinor(fees, usd),
    );

PriceObservation observation(String date, String price) => PriceObservation(
      date: LocalDate.parse(date),
      price: amount(price),
    );

void main() {
  group('lots', () {
    test('every acquisition is a lot, at its recorded price', () {
      final lots = holdingLots(<InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.vest,
          day: 15,
          quantity: '20',
          price: '178.20',
        ),
        transaction(
          type: InvestmentTransactionType.buy,
          day: 2,
          quantity: '10',
          price: '120.00',
        ),
        transaction(
          type: InvestmentTransactionType.esppPurchase,
          day: 20,
          quantity: '12',
          price: '95.00',
        ),
      ]);

      final acquired = <HoldingOrigin>[for (final lot in lots) lot.origin];
      expect(acquired, <HoldingOrigin>[
        HoldingOrigin.bought,
        HoldingOrigin.vest,
        HoldingOrigin.purchasePlan,
      ]);
      final shareCounts = <Decimal>[for (final lot in lots) lot.shares];
      expect(shareCounts, <Decimal>[
        amount('10'),
        amount('20'),
        amount('12'),
      ]);
      final prices = <Decimal?>[for (final lot in lots) lot.price];
      expect(prices, <Decimal?>[
        amount('120.00'),
        amount('178.20'),
        amount('95.00'),
      ]);
    });

    test('a lot without a price takes the amount divided by the shares', () {
      final lots = holdingLots(<InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          day: 3,
          quantity: '4',
          amountMinor: 40000,
        ),
      ]);
      expect(lots.single.price, amount('100'));
    });

    test('a sale, a dividend and a split make no lot', () {
      final lots = holdingLots(<InvestmentTransaction>[
        transaction(type: InvestmentTransactionType.buy, day: 1),
        transaction(type: InvestmentTransactionType.sell, day: 2),
        transaction(type: InvestmentTransactionType.dividend, day: 3),
        transaction(type: InvestmentTransactionType.split, day: 4),
      ]);
      expect(lots, hasLength(1));
      expect(lots.single.origin, HoldingOrigin.bought);
    });

    test('a lot without a price and without an amount is Missing', () {
      final lots = holdingLots(<InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.transferIn,
          day: 5,
          quantity: '7',
        ),
      ]);
      expect(lots.single.price, isNull);
      expect(lots.single.origin, HoldingOrigin.transferred);
    });
  });

  group('origins', () {
    test('the shares of each origin add to exactly 100%', () {
      final origins = holdingOrigins(<InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.vest,
          day: 1,
          quantity: '61',
        ),
        transaction(
          type: InvestmentTransactionType.esppPurchase,
          day: 2,
          quantity: '32',
        ),
        transaction(
          type: InvestmentTransactionType.buy,
          day: 3,
          quantity: '7',
        ),
      ]);

      expect(origins.shares, amount('100'));
      final order = <HoldingOrigin>[
        for (final row in origins.rows) row.origin,
      ];
      expect(order, <HoldingOrigin>[
        HoldingOrigin.vest,
        HoldingOrigin.purchasePlan,
        HoldingOrigin.bought,
      ]);
      final shares = <Percent>[for (final row in origins.rows) row.share];
      expect(shares, <Percent>[
        Percent.fromPoints(amount('61')),
        Percent.fromPoints(amount('32')),
        Percent.fromPoints(amount('7')),
      ]);
    });

    test('an origin with no shares is absent', () {
      final origins = holdingOrigins(<InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.vest,
          day: 1,
          quantity: '20',
        ),
      ]);
      expect(origins.rows, hasLength(1));
      expect(origins.rows.single.share, Percent.fromPoints(amount('100')));
    });

    test('no acquisition gives no row and no share', () {
      final origins = holdingOrigins(<InvestmentTransaction>[
        transaction(type: InvestmentTransactionType.dividend, day: 1),
      ]);
      expect(origins.shares, Decimal.zero);
      expect(origins.rows, isEmpty);
    });
  });

  group('price series', () {
    final quotes = <PriceObservation>[
      observation('2025-12-31', '100'),
      observation('2026-01-31', '110'),
      observation('2026-02-28', '120'),
      observation('2026-03-31', '130'),
      observation('2026-04-14', '140'),
    ];
    final today = LocalDate(2026, 4, 15);

    test('a year keeps one point a month and the latest quote', () {
      final series = holdingPriceSeries(
        observations: quotes,
        period: HoldingPeriod.oneYear,
        today: today,
        currency: usd,
      );
      final dates = <LocalDate>[for (final point in series.points) point.date];
      expect(dates, <LocalDate>[
        LocalDate(2025, 12, 31),
        LocalDate(2026, 1, 31),
        LocalDate(2026, 2, 28),
        LocalDate(2026, 3, 31),
        LocalDate(2026, 4, 14),
      ]);
      expect(series.change, dollars(40));
      expect(series.changePercent!.value.toStringAsFixed(2), '40.00');
    });

    test('a month keeps only its own points', () {
      final series = holdingPriceSeries(
        observations: quotes,
        period: HoldingPeriod.oneMonth,
        today: today,
        currency: usd,
      );
      expect(series.points, hasLength(2));
      expect(series.points.first.date, LocalDate(2026, 3, 31));
      expect(series.change, dollars(10));
    });

    test('a day uses the two latest quotes', () {
      final series = holdingPriceSeries(
        observations: quotes,
        period: HoldingPeriod.oneDay,
        today: today,
        currency: usd,
      );
      expect(series.points, hasLength(2));
      expect(series.points.last.price, amount('140'));
      expect(series.change, dollars(10));
    });

    test('one quote gives no line and a Missing change', () {
      final series = holdingPriceSeries(
        observations: <PriceObservation>[quotes.last],
        period: HoldingPeriod.oneYear,
        today: today,
        currency: usd,
      );
      expect(series.points, isEmpty);
      expect(series.change, isNull);
      expect(series.changePercent, isNull);
    });

    test('no quote gives no line', () {
      final series = holdingPriceSeries(
        observations: const <PriceObservation>[],
        period: HoldingPeriod.all,
        today: today,
        currency: usd,
      );
      expect(series.points, isEmpty);
      expect(series.change, isNull);
    });

    test('a quote after today is not used', () {
      final series = holdingPriceSeries(
        observations: quotes,
        period: HoldingPeriod.oneYear,
        today: LocalDate(2026, 3, 1),
        currency: usd,
      );
      expect(series.points.last.date, LocalDate(2026, 2, 28));
      expect(series.change, dollars(20));
    });

    test('a fall gives a negative change', () {
      final series = holdingPriceSeries(
        observations: <PriceObservation>[
          observation('2026-03-31', '130'),
          observation('2026-04-14', '120'),
        ],
        period: HoldingPeriod.oneMonth,
        today: today,
        currency: usd,
      );
      expect(series.change, dollars(-10));
      expect(series.changePercent!.value.toStringAsFixed(2), '-7.69');
    });
  });
}
