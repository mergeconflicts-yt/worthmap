// X43f (SPEC 4.5; SCREENS X43f): the dividend calendar and the totals.
//
// Twelve received months and six expected months. An expected month repeats
// last year's dividend at the same date and amount (SCREENS X43f), so it is an
// estimate. A missing rate makes a total Missing, never zero.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/dividends.dart';
import 'package:contour/domain/investments/position.dart';
import 'package:contour/domain/prices/exchange_rate.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

final LocalDate today = LocalDate(2026, 12, 1);

InvestmentTransaction dividend(
  String date,
  int amountMinor, {
  String security = 'VTI',
  Currency currency = usd,
}) =>
    InvestmentTransaction(
      id: 'div-$date',
      type: InvestmentTransactionType.dividend,
      date: LocalDate.parse(date),
      accountId: 'brokerage',
      securityId: security,
      quantity: Decimal.zero,
      currency: currency,
      amount: Money.fromMinor(amountMinor, currency),
    );

ExchangeRate? noRate(
  String securityId,
  Currency currency,
  LocalDate date,
) =>
    null;

void main() {
  test('the calendar has twelve received and six expected months', () {
    final summary = dividendsSummary(
      transactions: <InvestmentTransaction>[dividend('2026-06-15', 9500)],
      mainCurrency: usd,
      today: today,
      rateOn: noRate,
    );

    expect(summary.months, hasLength(18));
    expect(summary.months.first.month, LocalDate(2026, 1, 1));
    expect(summary.months[11].state, DividendMonthState.received);
    expect(summary.months[12].state, DividendMonthState.expected);
    expect(summary.months[12].month, LocalDate(2027, 1, 1));
  });

  test('the yearly and trailing totals use recorded dividends', () {
    final summary = dividendsSummary(
      transactions: <InvestmentTransaction>[
        dividend('2026-03-15', 9500),
        dividend('2026-06-15', 9800),
        dividend('2025-09-15', 4000),
        dividend('2025-11-15', 1200),
      ],
      mainCurrency: usd,
      today: today,
      rateOn: noRate,
    );

    expect(summary.receivedThisYear, Money.fromMinor(19300, usd));
    expect(summary.last12Months, Money.fromMinor(19300, usd));
    expect(summary.holdingCount, 1);
  });

  test('an expected month repeats the same month a year earlier', () {
    final summary = dividendsSummary(
      transactions: <InvestmentTransaction>[
        dividend('2026-02-15', 9500),
        dividend('2026-03-15', 4500),
      ],
      mainCurrency: usd,
      today: today,
      rateOn: noRate,
    );

    final expected = summary.months
        .where((month) => month.state == DividendMonthState.expected)
        .toList();
    expect(expected[1].month, LocalDate(2027, 2, 1));
    expect(expected[1].amount, Money.fromMinor(9500, usd));
    expect(expected[2].amount, Money.fromMinor(4500, usd));
    expect(summary.expectedNext6Months, Money.fromMinor(14000, usd));
  });

  test('a month with no earlier dividend has no amount', () {
    final summary = dividendsSummary(
      transactions: <InvestmentTransaction>[dividend('2026-06-15', 9500)],
      mainCurrency: usd,
      today: today,
      rateOn: noRate,
    );

    expect(summary.months[13].amount, isNull);
  });

  test('a foreign dividend without a rate makes the totals Missing', () {
    final summary = dividendsSummary(
      transactions: <InvestmentTransaction>[
        dividend('2026-06-15', 9500, currency: Currency.inr),
      ],
      mainCurrency: usd,
      today: today,
      rateOn: noRate,
    );

    expect(summary.isMissing, isTrue);
    expect(summary.receivedThisYear, isNull);
    expect(summary.last12Months, isNull);
    expect(summary.expectedNext6Months, isNull);
    expect(summary.months[12].amount, isNull);
  });

  test('yield on cost is dividends divided by invested', () {
    expect(
      yieldOnCost(Money.fromMinor(18000, usd), Money.fromMinor(3800000, usd))!
          .toStringAsFixed(4),
      '0.0047',
    );
    expect(yieldOnCost(Money.fromMinor(18000, usd), null), isNull);
    expect(yieldOnCost(null, Money.fromMinor(3800000, usd)), isNull);
    expect(yieldOnCost(Money.zero(usd), Money.zero(usd)), isNull);
  });
}
