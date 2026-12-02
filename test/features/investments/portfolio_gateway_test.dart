// X43 (SPEC 4.5; Appendix A): the portfolio preparation.
//
// The 12 Appendix A holdings total $129,800.26 with $6,000 of brokerage cash.
// NVDA is largest at 24.0%; the currencies split USD 82.9%, INR 9.7% and TWD
// 7.4%. A missing price, rate or account balance makes the total Missing. A
// sold holding is not held.

import 'package:contour/app/portfolio_gateway.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/occurrences.dart';
import 'package:contour/data/repositories/portfolio.dart';
import 'package:contour/data/repositories/prices.dart';
import 'package:contour/domain/investments/value_history.dart';
import 'package:contour/domain/returns/returns.dart';
import 'package:contour/features/investments/portfolio_models.dart';
import 'package:flutter_test/flutter_test.dart';

final LocalDate _today = LocalDate(2026, 10, 13);

SecurityRow _security(
  String symbol,
  String currency, {
  String assetClass = 'stocks',
}) =>
    SecurityRow(
      id: 'sec-$symbol',
      symbol: symbol,
      exchange: currency == 'USD' ? 'US' : 'LOCAL',
      name: symbol,
      currency: currency,
      type: 'stock',
      assetClass: assetClass,
    );

InvestmentTransactionRow _buy(
  String symbol,
  String quantity,
  String currency, {
  String price = '1',
  String date = '2026-01-02',
  String type = 'buy',
}) =>
    InvestmentTransactionRow(
      id: 'trade-$symbol-$type',
      holdingId: 'hold-$symbol',
      date: date,
      type: type,
      quantityDecimal: quantity,
      currency: currency,
      priceDecimal: price,
    );

ManualQuoteRow _quote(String symbol, String currency, String price) =>
    ManualQuoteRow(
      id: 'quote-$symbol',
      securityId: 'sec-$symbol',
      date: _today.toString(),
      priceDecimal: price,
      currency: currency,
      basis: 'unadjusted',
      source: 'manual',
    );

FxRateRow _fx(String quote, String rate) => FxRateRow(
      id: 'fx-$quote',
      baseCurrency: 'USD',
      quoteCurrency: quote,
      date: _today.toString(),
      rateDecimal: rate,
      source: 'manual',
    );

PortfolioHoldingRead _holding({
  required String symbol,
  required String quantity,
  required String currency,
  required String price,
  String? previousPrice,
  String account = 'brokerage',
  FxRateRow? fx,
  List<FxRateRow> fxHistory = const <FxRateRow>[],
  String buyPrice = '1',
  String assetClass = 'stocks',
}) =>
    PortfolioHoldingRead(
      holdingId: 'hold-$symbol',
      accountId: account,
      security: _security(symbol, currency, assetClass: assetClass),
      transactions: <InvestmentTransactionRow>[
        _buy(symbol, quantity, currency, price: buyPrice),
      ],
      quote: _quote(symbol, currency, price),
      previousQuote: previousPrice == null
          ? null
          : ManualQuoteRow(
              id: 'previous-$symbol',
              securityId: 'sec-$symbol',
              date: '2026-10-12',
              priceDecimal: previousPrice,
              currency: currency,
              basis: 'unadjusted',
              source: 'manual',
            ),
      fx: fx,
      fxHistory: fxHistory,
    );

List<PortfolioHoldingRead> _appendixAHoldings() => <PortfolioHoldingRead>[
      _holding(
        symbol: 'VTI',
        quantity: '125',
        currency: 'USD',
        price: '304.00',
        account: 'brokerage',
      ),
      _holding(
        symbol: 'NVDA',
        quantity: '158',
        currency: 'USD',
        price: '197.47',
        account: 'employer',
      ),
      _holding(symbol: 'BND', quantity: '200', currency: 'USD', price: '75.00'),
      _holding(
        symbol: 'FLEXI',
        quantity: '8820',
        currency: 'INR',
        price: '80.00',
        fx: _fx('INR', '84.00'),
      ),
      _holding(
        symbol: 'AAPL',
        quantity: '32',
        currency: 'USD',
        price: '237.50',
      ),
      _holding(
        symbol: '0050',
        quantity: '1000',
        currency: 'TWD',
        price: '192.00',
        fx: _fx('TWD', '32.00'),
      ),
      _holding(symbol: 'GLD', quantity: '16', currency: 'USD', price: '300.00'),
      _holding(
        symbol: 'NIFTY',
        quantity: '1260',
        currency: 'INR',
        price: '280.00',
        fx: _fx('INR', '84.00'),
      ),
      _holding(
        symbol: 'TSMC',
        quantity: '100',
        currency: 'TWD',
        price: '1152.00',
        fx: _fx('TWD', '32.00'),
      ),
      _holding(symbol: 'JPM', quantity: '10', currency: 'USD', price: '260.00'),
      _holding(symbol: 'JNJ', quantity: '15', currency: 'USD', price: '160.00'),
    ];

List<PortfolioAccountRead> _appendixAAccounts() => <PortfolioAccountRead>[
      const PortfolioAccountRead(
        id: 'brokerage',
        name: 'Brokerage',
        currencyCode: 'USD',
        balanceMinor: 9860000,
      ),
      const PortfolioAccountRead(
        id: 'employer',
        name: 'Employer share account',
        currencyCode: 'USD',
        balanceMinor: 3120026,
      ),
    ];

void main() {
  test('the Appendix A holdings and cash total \$129,800.26', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: _appendixAHoldings(),
      accounts: _appendixAAccounts(),
    );

    expect(view.value, Money.fromMinor(12980026, Currency.usd));
    expect(view.valueMissing, isFalse);
    expect(view.heldCount, 12);
    // SCREENS X43 names NVDA at 24.0%, but VTI is the larger value ($38,000,
    // 29.3%). This build follows the value and records `X43-LARGEST`.
    expect(view.largestSymbol, 'VTI');
    expect(view.largestShare!.value.toStringAsFixed(1), '29.3');
  });

  test('the cash is the account balance less its holdings', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: _appendixAHoldings(),
      accounts: _appendixAAccounts(),
    );

    final cash = view.holdings.where((h) => h.assetClass == 'cash');
    expect(cash, hasLength(1));
    expect(cash.single.value, Money.fromMinor(600000, Currency.usd));
  });

  test('the currencies split by largest remainder', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: _appendixAHoldings(),
      accounts: _appendixAAccounts(),
    );

    expect(
      <String>[for (final c in view.currencies) c.code],
      <String>['USD', 'INR', 'TWD'],
    );
    expect(
      <String>[
        for (final c in view.currencies) c.share.value.toStringAsFixed(1),
      ],
      <String>['82.9', '9.7', '7.4'],
    );
  });

  test('a missing price makes the total Missing', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: <PortfolioHoldingRead>[
        _holding(
          symbol: 'VTI',
          quantity: '125',
          currency: 'USD',
          price: '304.00',
        ),
        PortfolioHoldingRead(
          holdingId: 'hold-EMPTY',
          accountId: 'brokerage',
          security: _security('EMPTY', 'USD'),
          transactions: <InvestmentTransactionRow>[_buy('EMPTY', '10', 'USD')],
        ),
      ],
      accounts: const <PortfolioAccountRead>[],
    );

    expect(view.value, isNull);
    expect(view.valueMissing, isTrue);
  });

  test('a missing account balance makes the total Missing', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: _appendixAHoldings(),
      accounts: const <PortfolioAccountRead>[
        PortfolioAccountRead(
          id: 'brokerage',
          name: 'Brokerage',
          currencyCode: 'USD',
          balanceMinor: null,
        ),
      ],
    );

    expect(view.value, isNull);
    expect(view.valueMissing, isTrue);
  });

  test('a foreign holding with no rate makes the total Missing', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: <PortfolioHoldingRead>[
        _holding(
          symbol: 'FLEXI',
          quantity: '8820',
          currency: 'INR',
          price: '80.00',
        ),
      ],
      accounts: const <PortfolioAccountRead>[],
    );

    expect(view.value, isNull);
    expect(view.valueMissing, isTrue);
  });

  test('today change uses the previous quote and marks its percent', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: <PortfolioHoldingRead>[
        _holding(
          symbol: 'VTI',
          quantity: '100',
          currency: 'USD',
          price: '10.00',
          previousPrice: '9.90',
        ),
      ],
      accounts: const <PortfolioAccountRead>[],
    );

    expect(view.value, Money.fromMinor(100000, Currency.usd));
    expect(view.todayChange, Money.fromMinor(1000, Currency.usd));
    expect(view.todayPercent!.value.toStringAsFixed(1), '1.0');
    expect(view.changeFor(PortfolioPeriod.oneDay), isNotNull);
    expect(view.changeFor(PortfolioPeriod.oneMonth), isNull);
  });

  test('invested, unrealised and realised use the purchase-date rates', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: <PortfolioHoldingRead>[
        _holding(
          symbol: 'VTI',
          quantity: '100',
          currency: 'USD',
          price: '304.00',
          buyPrice: '200.00',
        ),
        _holding(
          symbol: 'FLEXI',
          quantity: '100',
          currency: 'INR',
          price: '80.00',
          buyPrice: '50.00',
          fx: _fx('INR', '80.00'),
          fxHistory: <FxRateRow>[
            const FxRateRow(
              id: 'fx-old',
              baseCurrency: 'USD',
              quoteCurrency: 'INR',
              date: '2024-01-01',
              rateDecimal: '100.00',
              source: 'manual',
            ),
          ],
        ),
        PortfolioHoldingRead(
          holdingId: 'hold-SOLD',
          accountId: 'brokerage',
          security: _security('SOLD', 'USD'),
          transactions: <InvestmentTransactionRow>[
            _buy('SOLD', '100', 'USD', price: '50.00'),
            _buy(
              'SOLD',
              '100',
              'USD',
              price: '55.30',
              date: '2026-05-02',
              type: 'sell',
            ),
          ],
        ),
      ],
      accounts: const <PortfolioAccountRead>[
        PortfolioAccountRead(
          id: 'brokerage',
          name: 'Brokerage',
          currencyCode: 'USD',
          balanceMinor: 3650000,
        ),
      ],
    );

    // VTI 20,000 + Flexi 50 + cash 6,000 = 26,050. Value 30,400 + 100 + 6,000.
    expect(view.unrealised, Money.fromMinor(1045000, Currency.usd));
    expect(view.unrealisedPercent!.value.toStringAsFixed(1), '40.1');
    expect(view.realisedThisYear, Money.fromMinor(53000, Currency.usd));
    expect(view.investedMissing, isFalse);
  });

  test('regular investments list the next date per investment rule', () {
    ScheduleRow rule({
      required String name,
      required String kind,
      required String start,
      String? rrule,
      bool oneOff = false,
    }) =>
        ScheduleRow(
          id: 'rule-$name',
          name: name,
          kind: kind,
          accountId: null,
          amountMinor: 50000,
          currency: 'USD',
          amountState: 'known',
          startDate: start,
          endDate: null,
          rrule: rrule,
          isOneOff: oneOff,
          autoCreate: false,
          revision: 1,
        );

    final regular = regularInvestmentsFor(
      <ScheduleRow>[
        rule(
          name: 'VTI',
          kind: 'investment',
          start: '2026-10-25',
          rrule: 'FREQ=MONTHLY;BYMONTHDAY=25',
        ),
        rule(
          name: 'Bonus',
          kind: 'investment',
          start: '2026-11-01',
          oneOff: true,
        ),
        rule(
          name: 'Netflix',
          kind: 'subscription',
          start: '2026-10-18',
          rrule: 'FREQ=MONTHLY;BYMONTHDAY=18',
        ),
      ],
      today: _today,
    );

    expect(
      <String>[for (final item in regular) item.name],
      <String>['VTI', 'Bonus'],
    );
    expect(regular.first.date, LocalDate(2026, 10, 25));
    expect(regular.first.amountMinor, 50000);
    expect(regular.last.date, LocalDate(2026, 11, 1));
  });

  test('a holding with no previous quote leaves today Missing', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: <PortfolioHoldingRead>[
        _holding(
          symbol: 'VTI',
          quantity: '100',
          currency: 'USD',
          price: '10.00',
        ),
      ],
      accounts: const <PortfolioAccountRead>[],
    );

    expect(view.todayChange, isNull);
    expect(view.todayPercent, isNull);
  });

  test('no holdings and no cash is None recorded, not zero', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: const <PortfolioHoldingRead>[],
      accounts: const <PortfolioAccountRead>[],
    );

    expect(view.isEmpty, isTrue);
    expect(view.value, isNull);
    expect(view.valueMissing, isFalse);
  });

  test('a sold holding is not held and is not counted', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: <PortfolioHoldingRead>[
        _holding(
          symbol: 'VTI',
          quantity: '0',
          currency: 'USD',
          price: '10.00',
        ),
        _holding(
          symbol: 'BND',
          quantity: '200',
          currency: 'USD',
          price: '75.00',
        ),
      ],
      accounts: const <PortfolioAccountRead>[],
    );

    expect(view.heldCount, 1);
    expect(view.value, Money.fromMinor(1500000, Currency.usd));
  });

  test('a period change uses two history points', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: const <PortfolioHoldingRead>[],
      accounts: const <PortfolioAccountRead>[],
      history: <PortfolioHistoryPoint>[
        _historyPoint(LocalDate(2026, 8, 31), 100000),
        _historyPoint(LocalDate(2026, 9, 30), 110000),
        _historyPoint(LocalDate(2026, 10, 13), 120000),
      ],
    );

    final month = view.changeFor(PortfolioPeriod.oneMonth)!;
    // 1M opens at the 30 September point: 120,000 less 110,000.
    expect(month.amount, Money.fromMinor(10000, Currency.usd));
    expect(month.percent, isNotNull);

    final all = view.changeFor(PortfolioPeriod.all)!;
    expect(all.amount, Money.fromMinor(20000, Currency.usd));
  });

  test('a deposit in the period is not a gain', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: const <PortfolioHoldingRead>[],
      accounts: const <PortfolioAccountRead>[],
      history: <PortfolioHistoryPoint>[
        _historyPoint(LocalDate(2026, 9, 30), 100000),
        _historyPoint(LocalDate(2026, 10, 13), 150000),
      ],
      flows: <ReturnFlow>[
        // A deposit of 50,000 on 2 October: negative for the investor.
        ReturnFlow(
          date: LocalDate(2026, 10, 2),
          amount: Money.fromMinor(-50000, Currency.usd),
        ),
      ],
    );

    final month = view.changeFor(PortfolioPeriod.oneMonth)!;
    expect(month.amount, Money.zero(Currency.usd));
  });

  test('a Missing history point gives no period change', () {
    final view = preparePortfolio(
      mainCurrency: Currency.usd,
      today: _today,
      rows: const <PortfolioHoldingRead>[],
      accounts: const <PortfolioAccountRead>[],
      history: <PortfolioHistoryPoint>[
        PortfolioHistoryPoint(
          date: LocalDate(2026, 9, 30),
          value: null,
          estimated: false,
        ),
        _historyPoint(LocalDate(2026, 10, 13), 120000),
      ],
    );

    expect(view.changeFor(PortfolioPeriod.oneMonth), isNull);
  });
}

PortfolioHistoryPoint _historyPoint(LocalDate date, int minor) =>
    PortfolioHistoryPoint(
      date: date,
      value: Money.fromMinor(minor, Currency.usd),
      estimated: false,
    );
