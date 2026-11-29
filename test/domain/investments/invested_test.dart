// SPEC 4.5, 13.13; Appendix A: invested and realised in the main currency.
//
// Invested is the cost basis of the shares held now, at the purchase-date
// rate. A sale removes the average share of that cost and fixes its realised
// gain at the sale. A missing rate makes the result Missing, never zero. A
// split changes the quantity only.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/invested.dart';
import 'package:contour/domain/investments/position.dart';
import 'package:contour/domain/prices/exchange_rate.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

ExchangeRate pair(String quote, String rate) => ExchangeRate(
      base: Currency.usd,
      quote: Currency.of(quote),
      rate: Decimal.parse(rate),
    );

InvestmentTransaction trade({
  required String id,
  required InvestmentTransactionType type,
  required String date,
  required String quantity,
  String currency = 'USD',
  String? price,
  String? amount,
  String? fees,
  String? tax,
  String? splitFactor,
}) {
  final code = Currency.of(currency);
  Money? money(String? text) =>
      text == null ? null : Money.fromDecimal(Decimal.parse(text), code);
  return InvestmentTransaction(
    id: id,
    type: type,
    date: LocalDate.parse(date),
    accountId: 'account',
    securityId: 'security',
    quantity: Decimal.parse(quantity),
    currency: code,
    price: price == null ? null : Decimal.parse(price),
    amount: money(amount),
    fees: money(fees),
    tax: money(tax),
    splitFactor: splitFactor == null ? null : Decimal.parse(splitFactor),
  );
}

ExchangeRate? Function(Currency, LocalDate) rates(
  Map<String, ExchangeRate> byCurrency,
) =>
    (Currency currency, LocalDate date) =>
        currency == Currency.usd ? null : byCurrency[currency.code];

void main() {
  test('a buy and a part sale give invested and realised', () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2026-01-02',
          quantity: '10',
          price: '100.00',
        ),
        trade(
          id: 'sell',
          type: InvestmentTransactionType.sell,
          date: '2026-05-02',
          quantity: '4',
          price: '150.00',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: rates(<String, ExchangeRate>{}),
    );

    expect(result.isMissing, isFalse);
    expect(result.invested, Money.fromMinor(60000, Currency.usd));
    expect(result.realisedAllTime, Money.fromMinor(20000, Currency.usd));
    expect(result.realisedThisYear, Money.fromMinor(20000, Currency.usd));
  });

  test('buy fees and tax stay in cost basis', () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2026-01-02',
          quantity: '10',
          price: '100.00',
          fees: '2.00',
          tax: '1.50',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: rates(<String, ExchangeRate>{}),
    );

    expect(result.invested, Money.fromMinor(100350, Currency.usd));
  });

  test('sale fees and tax reduce the proceeds', () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2026-01-02',
          quantity: '10',
          price: '100.00',
        ),
        trade(
          id: 'sell',
          type: InvestmentTransactionType.sell,
          date: '2026-05-02',
          quantity: '10',
          price: '150.00',
          fees: '3.00',
          tax: '2.00',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: rates(<String, ExchangeRate>{}),
    );

    expect(result.invested, Money.zero(Currency.usd));
    expect(result.realisedAllTime, Money.fromMinor(49500, Currency.usd));
  });

  test('a foreign buy uses the purchase-date rate', () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2026-01-02',
          quantity: '100',
          currency: 'INR',
          price: '10.00',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: rates(<String, ExchangeRate>{'INR': pair('INR', '50.00')}),
    );

    expect(result.invested, Money.fromMinor(2000, Currency.usd));
  });

  test('a missing purchase rate makes the result Missing', () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2026-01-02',
          quantity: '100',
          currency: 'INR',
          price: '10.00',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: rates(<String, ExchangeRate>{}),
    );

    expect(result.isMissing, isTrue);
    expect(result.invested, isNull);
    expect(result.realisedAllTime, isNull);
  });

  test('a split changes the quantity and keeps the cost', () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2026-01-02',
          quantity: '10',
          price: '100.00',
        ),
        trade(
          id: 'split',
          type: InvestmentTransactionType.split,
          date: '2026-02-02',
          quantity: '0',
          splitFactor: '2',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: rates(<String, ExchangeRate>{}),
    );

    expect(result.invested, Money.fromMinor(100000, Currency.usd));
  });

  test('a transfer out removes its share of the cost', () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2026-01-02',
          quantity: '10',
          price: '100.00',
        ),
        trade(
          id: 'out',
          type: InvestmentTransactionType.transferOut,
          date: '2026-03-02',
          quantity: '5',
          price: '120.00',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: rates(<String, ExchangeRate>{}),
    );

    expect(result.invested, Money.fromMinor(50000, Currency.usd));
    expect(result.realisedAllTime, Money.zero(Currency.usd));
  });

  test('realised separates this year from all time', () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2025-01-02',
          quantity: '10',
          price: '100.00',
        ),
        trade(
          id: 'sell-2025',
          type: InvestmentTransactionType.sell,
          date: '2025-05-02',
          quantity: '2',
          price: '120.00',
        ),
        trade(
          id: 'sell-2026',
          type: InvestmentTransactionType.sell,
          date: '2026-05-02',
          quantity: '2',
          price: '130.00',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: rates(<String, ExchangeRate>{}),
    );

    expect(result.realisedAllTime, Money.fromMinor(10000, Currency.usd));
    expect(result.realisedThisYear, Money.fromMinor(6000, Currency.usd));
  });

  test('more shares sold than held is rejected', () {
    expect(
      () => investedInMain(
        transactions: <InvestmentTransaction>[
          trade(
            id: 'buy',
            type: InvestmentTransactionType.buy,
            date: '2026-01-02',
            quantity: '10',
            price: '100.00',
          ),
          trade(
            id: 'sell',
            type: InvestmentTransactionType.sell,
            date: '2026-05-02',
            quantity: '11',
            price: '150.00',
          ),
        ],
        mainCurrency: Currency.usd,
        year: 2026,
        rateOn: rates(<String, ExchangeRate>{}),
      ),
      throwsArgumentError,
    );
  });

  test('a sale at a purchase-date rate fixes realised in the main currency',
      () {
    final result = investedInMain(
      transactions: <InvestmentTransaction>[
        trade(
          id: 'buy',
          type: InvestmentTransactionType.buy,
          date: '2026-01-02',
          quantity: '100',
          currency: 'INR',
          price: '10.00',
        ),
        trade(
          id: 'sell',
          type: InvestmentTransactionType.sell,
          date: '2026-05-02',
          quantity: '100',
          currency: 'INR',
          price: '12.00',
        ),
      ],
      mainCurrency: Currency.usd,
      year: 2026,
      rateOn: (Currency currency, LocalDate date) =>
          date == LocalDate(2026, 1, 2)
              ? pair('INR', '50.00')
              : pair('INR', '40.00'),
    );

    // Cost 1000 INR at 50 = $20; proceeds 1200 INR at 40 = $30.
    expect(result.invested, Money.zero(Currency.usd));
    expect(result.realisedAllTime, Money.fromMinor(1000, Currency.usd));
  });
}
