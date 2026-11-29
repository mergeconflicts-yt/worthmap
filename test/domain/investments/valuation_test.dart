// SPEC 4.5, 4.1; Appendix A: a held security valued in the main currency.
//
// value = quantity x price x FX rate, with one half-to-even round to the main
// currency's minor unit. A missing price or rate is Missing, never zero. A
// total with a held holding that is Missing is Missing, never a partial sum.
//
// Appendix A at the cut-off: 12 holdings total $129,800.26, VTI $38,000,
// NVDA $31,200.26, Flexi Cap Fund $8,400 (INR 84.00 per USD) and 0050 $6,000
// (TWD 32.00 per USD).

import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/valuation.dart';
import 'package:contour/domain/prices/exchange_rate.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

ExchangeRate pair(String base, String quote, String rate) => ExchangeRate(
      base: Currency.of(base),
      quote: Currency.of(quote),
      rate: Decimal.parse(rate),
    );

HoldingValue holding({
  required String id,
  required String quantity,
  required String currency,
  String? price,
  String? pairBase,
  String? pairQuote,
  String? rate,
  bool priceEstimated = false,
  bool rateEstimated = false,
}) =>
    valueHolding(
      holdingId: id,
      quantity: Decimal.parse(quantity),
      price: price == null ? null : Decimal.parse(price),
      currency: Currency.of(currency),
      mainCurrency: Currency.usd,
      rate: pairBase == null ? null : pair(pairBase, pairQuote!, rate!),
      priceEstimated: priceEstimated,
      rateEstimated: rateEstimated,
    );

void main() {
  test('a main-currency holding values at quantity x price', () {
    final vti = holding(
      id: 'vti',
      quantity: '125',
      currency: 'USD',
      price: '304.00',
    );

    expect(vti.value, Money.fromMinor(3800000, Currency.usd));
    expect(vti.isMissing, isFalse);
  });

  test('a foreign holding divides by the per-main rate (INR)', () {
    final fund = holding(
      id: 'flexi',
      quantity: '8820',
      currency: 'INR',
      price: '80.00',
      pairBase: 'USD',
      pairQuote: 'INR',
      rate: '84.00',
    );

    expect(fund.value, Money.fromMinor(840000, Currency.usd));
  });

  test('a foreign holding divides by the per-main rate (TWD)', () {
    final taiwan = holding(
      id: '0050',
      quantity: '1000',
      currency: 'TWD',
      price: '192.00',
      pairBase: 'USD',
      pairQuote: 'TWD',
      rate: '32.00',
    );

    expect(taiwan.value, Money.fromMinor(600000, Currency.usd));
  });

  test('a pair in the other direction multiplies', () {
    final eurHolding = holding(
      id: 'eur',
      quantity: '10',
      currency: 'EUR',
      price: '100.00',
      pairBase: 'EUR',
      pairQuote: 'USD',
      rate: '1.10',
    );

    expect(eurHolding.value, Money.fromMinor(110000, Currency.usd));
  });

  test('a missing price is Missing, never zero', () {
    final value = holding(id: 'x', quantity: '10', currency: 'USD');

    expect(value.value, isNull);
    expect(value.isMissing, isTrue);
  });

  test('a missing rate is Missing for a foreign holding', () {
    final value = holding(
      id: 'x',
      quantity: '10',
      currency: 'INR',
      price: '80.00',
    );

    expect(value.value, isNull);
    expect(value.isMissing, isTrue);
  });

  test('a pair that does not include the item currency is Missing', () {
    final value = holding(
      id: 'x',
      quantity: '10',
      currency: 'INR',
      price: '80.00',
      pairBase: 'EUR',
      pairQuote: 'USD',
      rate: '1.10',
    );

    expect(value.value, isNull);
    expect(value.isMissing, isTrue);
  });

  test('the conversion rounds half to even once', () {
    // 0.42 INR at 84.00 INR per USD is 0.005 USD: a tie that rounds to 0.00.
    final value = holding(
      id: 'tie',
      quantity: '1',
      currency: 'INR',
      price: '0.42',
      pairBase: 'USD',
      pairQuote: 'INR',
      rate: '84.00',
    );

    expect(value.value, Money.zero(Currency.usd));
  });

  test('the estimated flags reach the holding value', () {
    final value = holding(
      id: 'old',
      quantity: '10',
      currency: 'INR',
      price: '80.00',
      pairBase: 'USD',
      pairQuote: 'INR',
      rate: '84.00',
      priceEstimated: true,
      rateEstimated: true,
    );

    expect(value.priceEstimated, isTrue);
    expect(value.rateEstimated, isTrue);
    expect(value.isEstimated, isTrue);
  });

  test('a zero quantity is held at zero and is not Missing', () {
    final value = holding(
      id: 'sold',
      quantity: '0',
      currency: 'USD',
      price: '304.00',
    );

    expect(value.value, Money.zero(Currency.usd));
    expect(value.isHeld, isFalse);
  });

  test(r'the Appendix A holdings total $129,800.26', () {
    final values = <HoldingValue>[
      holding(id: 'vti', quantity: '125', currency: 'USD', price: '304.00'),
      holding(id: 'nvda', quantity: '158', currency: 'USD', price: '197.47'),
      holding(id: 'bnd', quantity: '200', currency: 'USD', price: '75.00'),
      holding(
        id: 'flexi',
        quantity: '8820',
        currency: 'INR',
        price: '80.00',
        pairBase: 'USD',
        pairQuote: 'INR',
        rate: '84.00',
      ),
      holding(id: 'aapl', quantity: '32', currency: 'USD', price: '237.50'),
      holding(
        id: '0050',
        quantity: '1000',
        currency: 'TWD',
        price: '192.00',
        pairBase: 'USD',
        pairQuote: 'TWD',
        rate: '32.00',
      ),
      holding(id: 'cash', quantity: '6000', currency: 'USD', price: '1.00'),
      holding(id: 'gld', quantity: '16', currency: 'USD', price: '300.00'),
      holding(
        id: 'nifty',
        quantity: '1260',
        currency: 'INR',
        price: '280.00',
        pairBase: 'USD',
        pairQuote: 'INR',
        rate: '84.00',
      ),
      holding(
        id: 'tsmc',
        quantity: '100',
        currency: 'TWD',
        price: '1152.00',
        pairBase: 'USD',
        pairQuote: 'TWD',
        rate: '32.00',
      ),
      holding(id: 'jpm', quantity: '10', currency: 'USD', price: '260.00'),
      holding(id: 'jnj', quantity: '15', currency: 'USD', price: '160.00'),
    ];

    final portfolio = valueHoldings(values, Currency.usd);

    expect(portfolio.total, Money.fromMinor(12980026, Currency.usd));
    expect(portfolio.isMissing, isFalse);
    expect(portfolio.heldCount, 12);
  });

  test('one Missing holding makes the total Missing', () {
    final portfolio = valueHoldings(
      <HoldingValue>[
        holding(id: 'vti', quantity: '125', currency: 'USD', price: '304.00'),
        holding(id: 'nvda', quantity: '158', currency: 'USD'),
      ],
      Currency.usd,
    );

    expect(portfolio.total, isNull);
    expect(portfolio.isMissing, isTrue);
  });

  test('a sold holding (zero shares) does not make the total Missing', () {
    final portfolio = valueHoldings(
      <HoldingValue>[
        holding(id: 'vti', quantity: '125', currency: 'USD', price: '304.00'),
        holding(id: 'sold', quantity: '0', currency: 'USD'),
      ],
      Currency.usd,
    );

    expect(portfolio.total, Money.fromMinor(3800000, Currency.usd));
    expect(portfolio.heldCount, 1);
  });

  test('an empty portfolio is None recorded, not zero', () {
    final portfolio = valueHoldings(const <HoldingValue>[], Currency.usd);

    expect(portfolio.total, isNull);
    expect(portfolio.isEmpty, isTrue);
    expect(portfolio.isMissing, isFalse);
  });
}
