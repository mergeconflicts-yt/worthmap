// X43e (SPEC 4.5, 6.7; SCREENS X43e): the read behind gains.
//
// Appendix A: value $129,800, invested $98,200, unrealised $31,600; realised
// +$2,140 in 2026; cash is named and left out of the gains.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/portfolio.dart';
import 'package:contour/data/repositories/prices.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

final LocalDate today = LocalDate(2026, 8, 15);

InvestmentTransactionRow tx({
  required String id,
  required String type,
  required String date,
  required String quantity,
  String? price,
  int? amountMinor,
  int? feeMinor,
}) =>
    InvestmentTransactionRow(
      id: id,
      holdingId: 'h-$id',
      date: date,
      type: type,
      quantityDecimal: quantity,
      priceDecimal: price,
      amountMinor: amountMinor,
      feeMinor: feeMinor,
      taxMinor: null,
      currency: 'USD',
      source: 'manual',
    );

PortfolioHoldingRead holding({
  required String symbol,
  required String id,
  required List<InvestmentTransactionRow> transactions,
  String? price,
}) =>
    PortfolioHoldingRead(
      holdingId: id,
      accountId: 'brokerage',
      security: SecurityRow(
        id: 's-$id',
        symbol: symbol,
        exchange: 'US',
        name: symbol,
        currency: 'USD',
        type: 'stock',
        assetClass: 'stocks',
        sector: 'Technology',
      ),
      transactions: transactions,
      quote: price == null
          ? null
          : ManualQuoteRow(
              id: 'q-$id',
              securityId: 's-$id',
              date: '2026-08-15',
              priceDecimal: price,
              currency: 'USD',
              basis: 'unadjusted',
              source: 'manual',
            ),
    );

void main() {
  test('the Appendix A totals and the order of the bars', () {
    final view = prepareGains(
      mainCurrency: usd,
      today: today,
      portfolioValue: Money.fromMinor(12980000, usd),
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'VTI',
          id: 'vti',
          price: '304.00',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'vti-buy',
              type: 'buy',
              date: '2023-10-02',
              quantity: '125',
              price: '216.00',
            ),
          ],
        ),
        holding(
          symbol: 'BND',
          id: 'bnd',
          price: '73.00',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'bnd-buy',
              type: 'buy',
              date: '2024-01-02',
              quantity: '200',
              price: '76.00',
            ),
          ],
        ),
      ],
    );

    expect(view.value, Money.fromMinor(5260000, usd));
    expect(view.invested, Money.fromMinor(4220000, usd));
    expect(view.unrealised, Money.fromMinor(1040000, usd));
    expect(view.holdings.first.symbol, 'VTI');
    expect(view.holdings.last.symbol, 'BND');
    expect(view.holdings.last.gain!.isNegative, isTrue);
    expect(view.cash, Money.fromMinor(7720000, usd));
    expect(view.lots, 2);
  });

  test('a sale is a row for the year and for all time', () {
    final view = prepareGains(
      mainCurrency: usd,
      today: today,
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'AAPL',
          id: 'aapl',
          price: '200.00',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'a-buy',
              type: 'buy',
              date: '2023-03-14',
              quantity: '20',
              price: '100.00',
            ),
            tx(
              id: 'a-sell',
              type: 'sell',
              date: '2026-03-14',
              quantity: '20',
              amountMinor: 250000,
            ),
          ],
        ),
      ],
    );

    expect(view.salesThisYear, hasLength(1));
    expect(view.salesAllTime, hasLength(1));
    expect(view.salesThisYear.single.symbol, 'AAPL');
    expect(view.salesThisYear.single.gain, Money.fromMinor(50000, usd));
    expect(view.realisedThisYear, Money.fromMinor(50000, usd));
  });

  test('dividends and fees count in the year', () {
    final view = prepareGains(
      mainCurrency: usd,
      today: today,
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'VTI',
          id: 'vti',
          price: '304.00',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'v-buy',
              type: 'buy',
              date: '2023-10-02',
              quantity: '10',
              price: '216.00',
              feeMinor: 300,
            ),
            tx(
              id: 'v-div',
              type: 'dividend',
              date: '2026-06-01',
              quantity: '0',
              amountMinor: 6000,
            ),
          ],
        ),
      ],
    );

    expect(view.dividendsThisYear, Money.fromMinor(6000, usd));
    expect(view.feesThisYear, Money.fromMinor(0, usd));
    expect(view.feesAllTime, Money.fromMinor(300, usd));
  });

  test('a holding with no price makes the gain Missing', () {
    final view = prepareGains(
      mainCurrency: usd,
      today: today,
      portfolioValue: Money.fromMinor(12980000, usd),
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'NVDA',
          id: 'nvda',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'n-buy',
              type: 'buy',
              date: '2024-02-15',
              quantity: '10',
              price: '138.60',
            ),
          ],
        ),
      ],
    );

    expect(view.value, isNull);
    expect(view.unrealised, isNull);
    expect(view.isMissing, isTrue);
    expect(view.cash, isNull);
  });
}
