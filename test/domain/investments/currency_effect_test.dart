// SPEC 4.5; SCREENS X43h: the currency effect.
//
// The local value converted at today's rate less the same value at the first
// purchase rate. A main-currency holding has no effect; a missing rate makes
// the effect Missing.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/currency_effect.dart';
import 'package:contour/domain/investments/position.dart';
import 'package:contour/domain/prices/exchange_rate.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;
const Currency inr = Currency.inr;

final LocalDate purchase = LocalDate(2024, 2, 15);
final LocalDate today = LocalDate(2026, 8, 15);

InvestmentTransaction acquisition({Currency currency = inr}) =>
    InvestmentTransaction(
      id: 'buy',
      type: InvestmentTransactionType.buy,
      date: purchase,
      accountId: 'brokerage',
      securityId: 's',
      quantity: Decimal.fromInt(10),
      currency: currency,
      price: Decimal.fromInt(100),
    );

/// INR per USD, as Appendix A records it.
ExchangeRate rate(String value) => ExchangeRate(
      base: usd,
      quote: inr,
      rate: Decimal.parse(value),
    );

void main() {
  test('a holding in the main currency has no currency effect', () {
    final effect = currencyEffectOf(
      transactions: <InvestmentTransaction>[acquisition(currency: usd)],
      quantity: Decimal.fromInt(10),
      price: Decimal.fromInt(120),
      securityCurrency: usd,
      mainCurrency: usd,
      rateOn: (Currency currency, LocalDate date) => null,
      rateToday: null,
    );

    expect(effect.amount, Money.zero(usd));
  });

  test('a weaker currency makes a negative effect', () {
    // 1000 INR at 80 INR/USD is $12.50; at 100 INR/USD it is $10.
    final effect = currencyEffectOf(
      transactions: <InvestmentTransaction>[acquisition()],
      quantity: Decimal.fromInt(10),
      price: Decimal.fromInt(100),
      securityCurrency: inr,
      mainCurrency: usd,
      rateOn: (Currency currency, LocalDate date) =>
          date == purchase ? rate('80') : null,
      rateToday: rate('100'),
    );

    expect(effect.amount, Money.fromMinor(-250, usd));
    expect(effect.currency, 'INR');
  });

  test('a stronger currency makes a positive effect', () {
    final effect = currencyEffectOf(
      transactions: <InvestmentTransaction>[acquisition()],
      quantity: Decimal.fromInt(10),
      price: Decimal.fromInt(100),
      securityCurrency: inr,
      mainCurrency: usd,
      rateOn: (Currency currency, LocalDate date) =>
          date == purchase ? rate('100') : null,
      rateToday: rate('80'),
    );

    expect(effect.amount, Money.fromMinor(250, usd));
  });

  test('a missing purchase rate makes the effect Missing', () {
    final effect = currencyEffectOf(
      transactions: <InvestmentTransaction>[acquisition()],
      quantity: Decimal.fromInt(10),
      price: Decimal.fromInt(100),
      securityCurrency: inr,
      mainCurrency: usd,
      rateOn: (Currency currency, LocalDate date) => null,
      rateToday: rate('100'),
    );

    expect(effect.amount, isNull);
  });

  test('a missing price or quantity makes the effect Missing', () {
    expect(
      currencyEffectOf(
        transactions: <InvestmentTransaction>[acquisition()],
        quantity: null,
        price: Decimal.fromInt(100),
        securityCurrency: inr,
        mainCurrency: usd,
        rateOn: (Currency currency, LocalDate date) => rate('80'),
        rateToday: rate('100'),
      ).amount,
      isNull,
    );
  });
}
