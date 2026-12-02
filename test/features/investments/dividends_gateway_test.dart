// X43f (SPEC 4.5; SCREENS X43f): the read behind dividends.
//
// The calendar repeats last year's dates and amounts as estimates; the
// holdings carry their recorded dividends and the yield on cost. A foreign
// dividend without a rate makes the totals Missing.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/portfolio.dart';
import 'package:contour/domain/investments/dividends.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

final LocalDate today = LocalDate(2026, 12, 1);

InvestmentTransactionRow tx({
  required String id,
  required String type,
  required String date,
  String quantity = '0',
  String? price,
  int? amountMinor,
  String currency = 'USD',
}) =>
    InvestmentTransactionRow(
      id: id,
      holdingId: 'h-$id',
      date: date,
      type: type,
      quantityDecimal: quantity,
      priceDecimal: price,
      amountMinor: amountMinor,
      feeMinor: null,
      taxMinor: null,
      currency: currency,
      source: 'manual',
    );

PortfolioHoldingRead holding({
  required String symbol,
  required String id,
  required List<InvestmentTransactionRow> transactions,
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
    );

void main() {
  test('the year total, the trailing total and the estimate', () {
    final view = prepareDividends(
      mainCurrency: usd,
      today: today,
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'VTI',
          id: 'vti',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'vti-buy',
              type: 'buy',
              date: '2023-10-02',
              quantity: '10',
              price: '216.00',
            ),
            tx(
              id: 'vti-div-1',
              type: 'dividend',
              date: '2026-02-15',
              amountMinor: 9500,
            ),
            tx(
              id: 'vti-div-2',
              type: 'dividend',
              date: '2026-05-15',
              amountMinor: 9800,
            ),
          ],
        ),
      ],
    );

    expect(view.receivedThisYear, Money.fromMinor(19300, usd));
    expect(view.last12Months, Money.fromMinor(19300, usd));
    expect(view.months, hasLength(18));
    expect(view.months[12].state, DividendMonthState.expected);
    expect(view.holdings.single.symbol, 'VTI');
    expect(view.holdings.single.dividends, Money.fromMinor(19300, usd));
    expect(view.holdings.single.yieldOnCost, isNotNull);
    expect(view.holdingCount, 1);
  });

  test('a holding with no dividend in the year is not listed', () {
    final view = prepareDividends(
      mainCurrency: usd,
      today: today,
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'BND',
          id: 'bnd',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'bnd-buy',
              type: 'buy',
              date: '2024-01-02',
              quantity: '10',
              price: '76.00',
            ),
          ],
        ),
      ],
    );

    expect(view.holdings, isEmpty);
    expect(view.receivedThisYear, isNull);
  });

  test('a foreign dividend without a rate makes the total Missing', () {
    final view = prepareDividends(
      mainCurrency: usd,
      today: today,
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'Nifty 50',
          id: 'nifty',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'nifty-div',
              type: 'dividend',
              date: '2026-06-15',
              amountMinor: 500000,
              currency: 'INR',
            ),
          ],
        ),
      ],
    );

    expect(view.isMissing, isTrue);
    expect(view.receivedThisYear, isNull);
    expect(view.months[12].amount, isNull);
  });
}
