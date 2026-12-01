// SPEC 4.5, 13.13; SCREENS X43e: the sale ledger and the flow totals.
//
// Realised gain is fixed per sale: proceeds less fees and tax, less the
// average cost of the shares sold. Dividends and fees are counted in the
// chosen year and all time. A missing rate makes the affected total Missing,
// never zero (SPEC 4.3).

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/invested.dart';
import 'package:contour/domain/investments/position.dart';
import 'package:contour/domain/prices/exchange_rate.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;
const Currency inr = Currency.inr;

Decimal amount(String value) => Decimal.parse(value);

Money dollars(int whole) => Money.fromMinor(whole * 100, usd);

InvestmentTransaction transaction({
  required InvestmentTransactionType type,
  required String date,
  required String quantity,
  int? price,
  int? amountMinor,
  int? feeMinor,
  int? taxMinor,
  Currency currency = usd,
  String security = 'AAPL',
}) =>
    InvestmentTransaction(
      id: '$type-$date',
      type: type,
      date: LocalDate.parse(date),
      accountId: 'brokerage',
      securityId: security,
      quantity: amount(quantity),
      currency: currency,
      price: price == null ? null : amount('$price'),
      amount:
          amountMinor == null ? null : Money.fromMinor(amountMinor, currency),
      fees: feeMinor == null ? null : Money.fromMinor(feeMinor, currency),
      tax: taxMinor == null ? null : Money.fromMinor(taxMinor, currency),
    );

ExchangeRate? noRate(Currency currency, LocalDate date) => null;

void main() {
  group('sale ledger', () {
    test('a sale records its quantity, proceeds, cost and gain', () {
      final result = investedInMain(
        transactions: <InvestmentTransaction>[
          transaction(
            type: InvestmentTransactionType.buy,
            date: '2023-03-14',
            quantity: '20',
            price: 100,
          ),
          transaction(
            type: InvestmentTransactionType.sell,
            date: '2026-03-14',
            quantity: '20',
            amountMinor: 250000,
          ),
        ],
        mainCurrency: usd,
        year: 2026,
        rateOn: noRate,
      );

      expect(result.sales, hasLength(1));
      final sale = result.sales.single;
      expect(sale.date, LocalDate(2026, 3, 14));
      expect(sale.securityId, 'AAPL');
      expect(sale.quantity, amount('20'));
      expect(sale.proceeds, dollars(2500));
      expect(sale.cost, dollars(2000));
      expect(sale.gain, dollars(500));
    });

    test('a sale in another year keeps its row and leaves the year total', () {
      final result = investedInMain(
        transactions: <InvestmentTransaction>[
          transaction(
            type: InvestmentTransactionType.buy,
            date: '2023-03-14',
            quantity: '20',
            price: 100,
          ),
          transaction(
            type: InvestmentTransactionType.sell,
            date: '2025-06-02',
            quantity: '10',
            amountMinor: 130000,
          ),
          transaction(
            type: InvestmentTransactionType.sell,
            date: '2026-03-14',
            quantity: '5',
            amountMinor: 70000,
          ),
        ],
        mainCurrency: usd,
        year: 2026,
        rateOn: noRate,
      );

      expect(result.sales, hasLength(2));
      expect(result.realisedThisYear, dollars(200));
      expect(result.realisedAllTime, dollars(500));
    });

    test('a sale without a rate has no gain and makes the total Missing', () {
      final result = investedInMain(
        transactions: <InvestmentTransaction>[
          transaction(
            type: InvestmentTransactionType.buy,
            date: '2023-03-14',
            quantity: '10',
            price: 100,
            currency: inr,
          ),
          transaction(
            type: InvestmentTransactionType.sell,
            date: '2026-03-14',
            quantity: '10',
            amountMinor: 130000,
            currency: inr,
          ),
        ],
        mainCurrency: usd,
        year: 2026,
        rateOn: noRate,
      );

      expect(result.sales, hasLength(1));
      expect(result.sales.single.gain, isNull);
      expect(result.realisedThisYear, isNull);
    });
  });

  group('flow totals', () {
    test('dividends and fees count in the chosen year and all time', () {
      final totals = investmentFlowTotals(
        transactions: <InvestmentTransaction>[
          transaction(
            type: InvestmentTransactionType.dividend,
            date: '2026-06-01',
            quantity: '0',
            amountMinor: 6000,
          ),
          transaction(
            type: InvestmentTransactionType.dividend,
            date: '2025-06-01',
            quantity: '0',
            amountMinor: 4000,
          ),
          transaction(
            type: InvestmentTransactionType.buy,
            date: '2026-02-01',
            quantity: '10',
            price: 100,
            feeMinor: 300,
          ),
          transaction(
            type: InvestmentTransactionType.sell,
            date: '2026-04-01',
            quantity: '5',
            amountMinor: 60000,
            feeMinor: 200,
            taxMinor: 100,
          ),
        ],
        mainCurrency: usd,
        year: 2026,
        rateOn: noRate,
      );

      expect(totals.dividends, dollars(60));
      expect(totals.dividendsAllTime, dollars(100));
      expect(totals.fees, dollars(6));
      expect(totals.feesAllTime, dollars(6));
    });

    test('a dividend without a rate makes the dividend total Missing', () {
      final totals = investmentFlowTotals(
        transactions: <InvestmentTransaction>[
          transaction(
            type: InvestmentTransactionType.dividend,
            date: '2026-06-01',
            quantity: '0',
            amountMinor: 6000,
            currency: inr,
          ),
        ],
        mainCurrency: usd,
        year: 2026,
        rateOn: noRate,
      );

      expect(totals.dividends, isNull);
      expect(totals.dividendsAllTime, isNull);
      expect(totals.fees, dollars(0));
    });
  });
}
