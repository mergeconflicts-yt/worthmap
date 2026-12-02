// X43h (SPEC 4.5, 6.7; SCREENS X43h): the read behind insights.
//
// The movers and the largest holding come from the prepared portfolio; the
// currency effect uses the first purchase rate; the money added is the sum of
// the regular investment rules.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/portfolio.dart';
import 'package:contour/data/repositories/prices.dart';
import 'package:contour/features/investments/portfolio_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

final LocalDate today = LocalDate(2026, 8, 15);

Percent _points(String value) => Percent.fromPoints(Decimal.parse(value));

InvestmentTransactionRow tx({
  required String id,
  required String type,
  required String date,
  required String quantity,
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
  required String currency,
  required List<InvestmentTransactionRow> transactions,
  String? price,
  List<FxRateRow> fxHistory = const <FxRateRow>[],
  FxRateRow? fx,
}) =>
    PortfolioHoldingRead(
      holdingId: id,
      accountId: 'brokerage',
      security: SecurityRow(
        id: 's-$id',
        symbol: symbol,
        exchange: 'US',
        name: symbol,
        currency: currency,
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
              currency: currency,
              basis: 'unadjusted',
              source: 'manual',
            ),
      fxHistory: fxHistory,
      fx: fx,
    );

FxRateRow fxRow(String date, String rate) => FxRateRow(
      id: 'fx-$date',
      baseCurrency: 'USD',
      quoteCurrency: 'INR',
      date: date,
      rateDecimal: rate,
      source: 'manual',
    );

PortfolioView _portfolio() => PortfolioView(
      mainCurrency: usd,
      value: Money.fromMinor(12980000, usd),
      valueMissing: false,
      valueEstimated: false,
      todayChange: Money.fromMinor(55000, usd),
      todayPercent: null,
      unrealised: null,
      unrealisedPercent: null,
      realisedThisYear: null,
      year: 2026,
      investedMissing: true,
      holdings: <PortfolioHoldingView>[
        const PortfolioHoldingView(
          symbol: 'NVDA',
          name: 'NVIDIA',
          assetClass: 'stocks',
          value: null,
          todayPercent: null,
          exchange: 'US',
        ),
      ],
      regularInvestments: <PortfolioRegularView>[
        const PortfolioRegularView(
          name: 'VTI',
          currency: 'USD',
          amountMinor: 50000,
          date: null,
        ),
      ],
      heroSeries: const <PortfolioPoint>[],
      currencies: const <PortfolioCurrencyView>[],
      largestSymbol: 'NVDA',
      largestShare: null,
    );

void main() {
  test('the movers, the largest holding and the money added', () {
    final portfolio = PortfolioView(
      mainCurrency: usd,
      value: Money.fromMinor(12980000, usd),
      valueMissing: false,
      valueEstimated: false,
      todayChange: null,
      todayPercent: null,
      unrealised: null,
      unrealisedPercent: null,
      realisedThisYear: null,
      year: 2026,
      investedMissing: true,
      holdings: <PortfolioHoldingView>[
        PortfolioHoldingView(
          symbol: 'NVDA',
          name: 'NVIDIA',
          assetClass: 'stocks',
          value: Money.fromMinor(3120000, usd),
          todayPercent: _points('1.1'),
          exchange: 'US',
        ),
        PortfolioHoldingView(
          symbol: 'JPM',
          name: 'JPMorgan',
          assetClass: 'stocks',
          value: Money.fromMinor(260000, usd),
          todayPercent: _points('-0.4'),
          exchange: 'US',
        ),
      ],
      regularInvestments: <PortfolioRegularView>[
        const PortfolioRegularView(
          name: 'VTI',
          currency: 'USD',
          amountMinor: 50000,
          date: null,
        ),
      ],
      heroSeries: const <PortfolioPoint>[],
      currencies: const <PortfolioCurrencyView>[],
      largestSymbol: 'NVDA',
      largestShare: _points('24'),
    );
    final view = prepareInsights(
      mainCurrency: usd,
      today: today,
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'NVDA',
          id: 'nvda',
          currency: 'USD',
          price: '197.47',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'n-buy',
              type: 'buy',
              date: '2024-02-15',
              quantity: '158',
              price: '138.60',
            ),
          ],
        ),
      ],
      portfolio: portfolio,
    );

    expect(view.movers.first.symbol, 'NVDA');
    expect(view.movers.last.symbol, 'JPM');
    expect(view.largestSymbol, 'NVDA');
    expect(view.monthlyAdded, Money.fromMinor(50000, usd));
    expect(view.monthlyNames, <String>['VTI']);
    expect(view.lots, 1);
    expect(view.splitsThisYear, 0);
  });

  test('a foreign holding has a currency effect from its first rate', () {
    final view = prepareInsights(
      mainCurrency: usd,
      today: today,
      rows: <PortfolioHoldingRead>[
        holding(
          symbol: 'Nifty 50',
          id: 'nifty',
          currency: 'INR',
          price: '100',
          transactions: <InvestmentTransactionRow>[
            tx(
              id: 'f-buy',
              type: 'buy',
              date: '2024-02-15',
              quantity: '10',
              price: '100',
              currency: 'INR',
            ),
          ],
          fxHistory: <FxRateRow>[fxRow('2024-02-15', '80')],
          fx: fxRow('2026-08-15', '100'),
        ),
      ],
      portfolio: _portfolio(),
    );

    expect(view.effectCurrencies, <String>['INR']);
    expect(view.currencyEffect, Money.fromMinor(-250, usd));
  });
}
