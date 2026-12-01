// X44 (SPEC 4.5, 6.7; SCREENS X44): the read behind the holding detail.
//
// Appendix A: NVDA 158 shares at $197.47 is $31,200.26, so the value, the
// cost basis and the two shares are checked here. A missing price makes the
// value and the gain Missing, never zero.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/portfolio.dart';
import 'package:contour/data/repositories/prices.dart';
import 'package:contour/domain/investments/holding_detail.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

final LocalDate today = LocalDate(2026, 8, 15);

InvestmentTransactionRow row({
  required String id,
  required String type,
  required String date,
  required String quantity,
  String? price,
  int? amountMinor,
}) =>
    InvestmentTransactionRow(
      id: id,
      holdingId: 'h-nvda',
      date: date,
      type: type,
      quantityDecimal: quantity,
      priceDecimal: price,
      amountMinor: amountMinor,
      feeMinor: null,
      taxMinor: null,
      currency: 'USD',
      source: 'manual',
    );

ManualQuoteRow quote(String date, String price, {String currency = 'USD'}) =>
    ManualQuoteRow(
      id: 'q-$date',
      securityId: 's-nvda',
      date: date,
      priceDecimal: price,
      currency: currency,
      basis: 'unadjusted',
      source: 'manual',
    );

PortfolioHoldingRead holding({
  List<InvestmentTransactionRow>? transactions,
  ManualQuoteRow? newest,
  ManualQuoteRow? previous,
}) =>
    PortfolioHoldingRead(
      holdingId: 'h-nvda',
      accountId: 'brokerage',
      security: const SecurityRow(
        id: 's-nvda',
        symbol: 'NVDA',
        exchange: 'Nasdaq',
        name: 'NVIDIA',
        currency: 'USD',
        type: 'stock',
        assetClass: 'stocks',
        sector: 'Technology',
      ),
      transactions: transactions ??
          <InvestmentTransactionRow>[
            row(
              id: 't-1',
              type: 'vest',
              date: '2026-02-15',
              quantity: '158',
              price: '138.60',
            ),
          ],
      quote: newest ?? quote('2026-08-15', '197.47'),
      previousQuote: previous ?? quote('2026-08-14', '195.30'),
    );

void main() {
  test('the Appendix A holding: value, invested and unrealised', () {
    final view = prepareHoldingDetail(
      mainCurrency: usd,
      today: today,
      row: holding(),
      quotes: <ManualQuoteRow>[
        quote('2026-02-15', '138.60'),
        quote('2026-08-15', '197.47'),
      ],
      portfolioValue: Money.fromMinor(12980026, usd),
      netWorth: Money.fromMinor(18000000, usd),
    );

    expect(view.quantity, Decimal.fromInt(158));
    expect(view.price, Decimal.parse('197.47'));
    expect(view.value, Money.fromMinor(3120026, usd));
    expect(view.invested, Money.fromMinor(2189880, usd));
    expect(view.unrealised, Money.fromMinor(930146, usd));
    expect(view.unrealisedPercent!.value.toStringAsFixed(2), '42.47');
    expect(view.ofInvestments!.value.toStringAsFixed(2), '24.04');
    expect(view.ofNetWorth!.value.toStringAsFixed(2), '17.33');
    expect(view.averageCost, Decimal.parse('138.6'));
    expect(view.todayChange, Money.fromMinor(34286, usd));
    expect(view.isEstimated, isFalse);
    expect(view.sector, 'Technology');
  });

  test('the recorded ways in build the lots and the origins', () {
    final view = prepareHoldingDetail(
      mainCurrency: usd,
      today: today,
      row: holding(
        transactions: <InvestmentTransactionRow>[
          row(
            id: 't-buy',
            type: 'buy',
            date: '2026-01-02',
            quantity: '100',
            price: '120',
          ),
          row(
            id: 't-vest',
            type: 'vest',
            date: '2026-02-15',
            quantity: '40',
            price: '138.60',
          ),
          row(
            id: 't-espp',
            type: 'esppPurchase',
            date: '2026-03-20',
            quantity: '18',
            price: '95',
          ),
        ],
      ),
      quotes: <ManualQuoteRow>[quote('2026-08-15', '197.47')],
    );

    expect(view.lots, hasLength(3));
    expect(view.lots.last.origin, HoldingOrigin.purchasePlan);
    expect(view.origins.shares, Decimal.fromInt(158));
    expect(view.origins.rows, hasLength(3));
  });

  test('a dividend is part of the facts', () {
    final view = prepareHoldingDetail(
      mainCurrency: usd,
      today: today,
      row: holding(
        transactions: <InvestmentTransactionRow>[
          row(
            id: 't-vest',
            type: 'vest',
            date: '2026-02-15',
            quantity: '158',
            price: '138.60',
          ),
          row(
            id: 't-div',
            type: 'dividend',
            date: '2026-06-01',
            quantity: '0',
            amountMinor: 6000,
          ),
        ],
      ),
      quotes: <ManualQuoteRow>[quote('2026-08-15', '197.47')],
    );

    expect(view.dividends, Money.fromMinor(6000, usd));
  });

  test('no price keeps the value, the gain and the shares Missing', () {
    final view = prepareHoldingDetail(
      mainCurrency: usd,
      today: today,
      row: PortfolioHoldingRead(
        holdingId: 'h-nvda',
        accountId: 'brokerage',
        security: const SecurityRow(
          id: 's-nvda',
          symbol: 'NVDA',
          exchange: 'Nasdaq',
          name: 'NVIDIA',
          currency: 'USD',
          type: 'stock',
          assetClass: 'stocks',
          sector: null,
        ),
        transactions: <InvestmentTransactionRow>[
          row(
            id: 't-vest',
            type: 'vest',
            date: '2026-02-15',
            quantity: '158',
            price: '138.60',
          ),
        ],
      ),
      quotes: const <ManualQuoteRow>[],
      portfolioValue: Money.fromMinor(12980026, usd),
      netWorth: Money.fromMinor(18000000, usd),
    );

    expect(view.value, isNull);
    expect(view.unrealised, isNull);
    expect(view.ofInvestments, isNull);
    expect(view.ofNetWorth, isNull);
    expect(view.todayChange, isNull);
    expect(view.series[HoldingPeriod.oneYear]!.points, isEmpty);
    expect(view.invested, Money.fromMinor(2189880, usd));
  });

  test('the series follow the period control', () {
    final quotes = <ManualQuoteRow>[
      for (final entry in <(String, String)>[
        ('2025-09-30', '150'),
        ('2025-12-31', '160'),
        ('2026-03-31', '170'),
        ('2026-06-30', '180'),
        ('2026-08-15', '197.47'),
      ])
        quote(entry.$1, entry.$2),
    ];
    final view = prepareHoldingDetail(
      mainCurrency: usd,
      today: today,
      row: holding(),
      quotes: quotes,
    );

    final year = view.series[HoldingPeriod.oneYear]!;
    expect(year.points, hasLength(5));
    expect(year.change, Money.fromMinor(4747, usd));
    expect(year.hasLine, isTrue);
    expect(view.series[HoldingPeriod.oneDay]!.points, hasLength(2));
  });

  test('an older newest price is Estimated', () {
    final view = prepareHoldingDetail(
      mainCurrency: usd,
      today: today,
      row: holding(newest: quote('2026-08-12', '197.47')),
      quotes: <ManualQuoteRow>[quote('2026-08-12', '197.47')],
    );
    expect(view.isEstimated, isTrue);
    expect(view.priceDate, LocalDate(2026, 8, 12));
  });
}
