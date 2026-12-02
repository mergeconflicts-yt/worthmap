// SPEC 4.5, 6.7; DECISIONS `X43-PERIOD-HISTORY`: the prepared history.
//
// A date takes the last quote on or before it, the shares held on it and the
// cash of that date. An older quote marks the point estimated; a date with no
// quote before it is Missing, never zero.

import 'package:contour/app/portfolio_history.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/portfolio.dart';
import 'package:contour/data/repositories/prices.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;

PortfolioHoldingRead _holding({
  List<InvestmentTransactionRow> transactions =
      const <InvestmentTransactionRow>[],
  List<FxRateRow> fxHistory = const <FxRateRow>[],
}) =>
    PortfolioHoldingRead(
      holdingId: 'h1',
      accountId: 'a1',
      security: const SecurityRow(
        id: 's1',
        symbol: 'VTI',
        exchange: 'US',
        name: 'Vanguard Total Stock Market ETF',
        currency: 'USD',
        type: 'etf',
        assetClass: 'equityEtfs',
      ),
      transactions: transactions,
      fxHistory: fxHistory,
    );

InvestmentTransactionRow _buy({
  required LocalDate date,
  String quantity = '10',
}) =>
    InvestmentTransactionRow(
      id: 't-${date.toString()}',
      holdingId: 'h1',
      date: date.toString(),
      type: 'buy',
      quantityDecimal: quantity,
      currency: 'USD',
      priceDecimal: '100',
    );

ManualQuoteRow _quote({required LocalDate date, required String price}) =>
    ManualQuoteRow(
      id: 'q-${date.toString()}',
      securityId: 's1',
      date: date.toString(),
      priceDecimal: price,
      currency: 'USD',
      basis: 'unadjusted',
      source: 'manual',
    );

void main() {
  test('a date takes the last quote on or before it', () {
    final history = preparePortfolioHistory(
      inputs: <PortfolioHistoryInput>[
        PortfolioHistoryInput(
          holding: _holding(
            transactions: <InvestmentTransactionRow>[
              _buy(date: LocalDate(2026, 1, 15)),
            ],
          ),
          quotes: <ManualQuoteRow>[
            _quote(date: LocalDate(2026, 1, 31), price: '110'),
            _quote(date: LocalDate(2026, 2, 28), price: '120'),
          ],
        ),
      ],
      mainCurrency: _usd,
      dates: <LocalDate>[LocalDate(2026, 2, 28)],
      cashAt: (LocalDate date) => Money.zero(_usd),
    );

    expect(history.single.value, Money.fromMinor(120000, _usd));
    expect(history.single.estimated, isFalse);
  });

  test('a quote older than the date marks the point estimated', () {
    final history = preparePortfolioHistory(
      inputs: <PortfolioHistoryInput>[
        PortfolioHistoryInput(
          holding: _holding(
            transactions: <InvestmentTransactionRow>[
              _buy(date: LocalDate(2026, 1, 15)),
            ],
          ),
          quotes: <ManualQuoteRow>[
            _quote(date: LocalDate(2026, 1, 31), price: '110'),
          ],
        ),
      ],
      mainCurrency: _usd,
      dates: <LocalDate>[LocalDate(2026, 2, 28)],
      cashAt: (LocalDate date) => Money.zero(_usd),
    );

    expect(history.single.estimated, isTrue);
    expect(history.single.value, Money.fromMinor(110000, _usd));
  });

  test('a date before every quote is Missing', () {
    final history = preparePortfolioHistory(
      inputs: <PortfolioHistoryInput>[
        PortfolioHistoryInput(
          holding: _holding(
            transactions: <InvestmentTransactionRow>[
              _buy(date: LocalDate(2026, 1, 15)),
            ],
          ),
          quotes: <ManualQuoteRow>[
            _quote(date: LocalDate(2026, 2, 28), price: '120'),
          ],
        ),
      ],
      mainCurrency: _usd,
      dates: <LocalDate>[LocalDate(2026, 1, 31)],
      cashAt: (LocalDate date) => Money.zero(_usd),
    );

    expect(history.single.value, isNull);
  });

  test('the cash of each date is added once', () {
    final history = preparePortfolioHistory(
      inputs: <PortfolioHistoryInput>[
        PortfolioHistoryInput(
          holding: _holding(
            transactions: <InvestmentTransactionRow>[
              _buy(date: LocalDate(2026, 1, 15)),
            ],
          ),
          quotes: <ManualQuoteRow>[
            _quote(date: LocalDate(2026, 2, 28), price: '120'),
          ],
        ),
      ],
      mainCurrency: _usd,
      dates: <LocalDate>[LocalDate(2026, 2, 28)],
      cashAt: (LocalDate date) => Money.fromMinor(5000, _usd),
    );

    expect(history.single.value, Money.fromMinor(125000, _usd));
  });
}
