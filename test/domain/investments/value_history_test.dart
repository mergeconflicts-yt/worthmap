// SPEC 4.5, 6.7; DECISIONS `X43-PERIOD-HISTORY`: the portfolio value history.
//
// The quantity comes from the transactions up to the date, the price from the
// dated lookup and the cash from the balance read. A missing part makes the
// point Missing; nothing is filled with zero.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/position.dart';
import 'package:contour/domain/investments/value_history.dart';
import 'package:contour/domain/prices/exchange_rate.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;
const Currency _inr = Currency.inr;

InvestmentTransaction _tx({
  required InvestmentTransactionType type,
  required LocalDate date,
  String quantity = '10',
  String price = '100',
  Currency currency = _usd,
}) =>
    InvestmentTransaction(
      id: 't-${date.toString()}-${type.name}',
      type: type,
      date: date,
      accountId: 'a1',
      securityId: 's1',
      quantity: Decimal.parse(quantity),
      currency: currency,
      price: Decimal.parse(price),
    );

HoldingHistory _holding({
  required List<InvestmentTransaction> transactions,
  Decimal? Function(LocalDate)? priceAt,
  ExchangeRate? Function(LocalDate)? rateAt,
  Currency currency = _usd,
}) =>
    HoldingHistory(
      holdingId: 'h1',
      securityId: 's1',
      currency: currency,
      transactions: transactions,
      priceAt: priceAt ?? (LocalDate date) => Decimal.fromInt(100),
      rateAt: rateAt ?? (LocalDate date) => null,
    );

void main() {
  test('the quantity follows the transactions up to the date', () {
    final transactions = <InvestmentTransaction>[
      _tx(type: InvestmentTransactionType.buy, date: LocalDate(2026, 8, 1)),
      _tx(
        type: InvestmentTransactionType.sell,
        date: LocalDate(2026, 8, 20),
        quantity: '4',
      ),
    ];

    expect(
      holdingQuantityAt(
        transactions: transactions,
        securityId: 's1',
        currency: _usd,
        date: LocalDate(2026, 7, 31),
      ),
      Decimal.zero,
    );
    expect(
      holdingQuantityAt(
        transactions: transactions,
        securityId: 's1',
        currency: _usd,
        date: LocalDate(2026, 8, 10),
      ),
      Decimal.fromInt(10),
    );
    expect(
      holdingQuantityAt(
        transactions: transactions,
        securityId: 's1',
        currency: _usd,
        date: LocalDate(2026, 8, 31),
      ),
      Decimal.fromInt(6),
    );
  });

  test('a value uses the shares, the price and the cash', () {
    final holding = _holding(
      transactions: <InvestmentTransaction>[
        _tx(type: InvestmentTransactionType.buy, date: LocalDate(2026, 8, 1)),
      ],
      priceAt: (LocalDate date) => Decimal.fromInt(120),
    );

    final value = portfolioValueAt(
      holdings: <HoldingHistory>[holding],
      mainCurrency: _usd,
      date: LocalDate(2026, 8, 31),
      cashAt: (LocalDate date) => Money.fromMinor(5000, _usd),
    );

    // 10 shares x $120 + $50 cash.
    expect(value, Money.fromMinor(125000, _usd));
  });

  test('a missing cash value makes the point Missing', () {
    final holding = _holding(
      transactions: <InvestmentTransaction>[
        _tx(type: InvestmentTransactionType.buy, date: LocalDate(2026, 8, 1)),
      ],
    );

    expect(
      portfolioValueAt(
        holdings: <HoldingHistory>[holding],
        mainCurrency: _usd,
        date: LocalDate(2026, 8, 31),
        cashAt: (LocalDate date) => null,
      ),
      isNull,
    );
  });

  test('a missing price makes the point Missing, never a partial sum', () {
    final holding = _holding(
      transactions: <InvestmentTransaction>[
        _tx(type: InvestmentTransactionType.buy, date: LocalDate(2026, 8, 1)),
      ],
      priceAt: (LocalDate date) => null,
    );

    expect(
      portfolioValueAt(
        holdings: <HoldingHistory>[holding],
        mainCurrency: _usd,
        date: LocalDate(2026, 8, 31),
        cashAt: (LocalDate date) => Money.fromMinor(5000, _usd),
      ),
      isNull,
    );
  });

  test('a sold-out holding adds nothing after the sale', () {
    final holding = _holding(
      transactions: <InvestmentTransaction>[
        _tx(type: InvestmentTransactionType.buy, date: LocalDate(2026, 8, 1)),
        _tx(
          type: InvestmentTransactionType.sell,
          date: LocalDate(2026, 8, 20),
          quantity: '10',
        ),
      ],
    );

    final after = portfolioValueAt(
      holdings: <HoldingHistory>[holding],
      mainCurrency: _usd,
      date: LocalDate(2026, 8, 31),
      cashAt: (LocalDate date) => Money.fromMinor(90000, _usd),
    );
    // Only the cash remains.
    expect(after, Money.fromMinor(90000, _usd));
  });

  test('a foreign holding converts at the dated rate', () {
    final holding = _holding(
      currency: _inr,
      transactions: <InvestmentTransaction>[
        _tx(
          type: InvestmentTransactionType.buy,
          date: LocalDate(2026, 8, 1),
          currency: _inr,
          price: '1000',
        ),
      ],
      priceAt: (LocalDate date) => Decimal.fromInt(1000),
      rateAt: (LocalDate date) => ExchangeRate(
        base: _inr,
        quote: _usd,
        rate: Decimal.parse('0.012'),
      ),
    );

    final value = portfolioValueAt(
      holdings: <HoldingHistory>[holding],
      mainCurrency: _usd,
      date: LocalDate(2026, 8, 31),
      cashAt: (LocalDate date) => Money.zero(_usd),
    );
    // 10 x 1000 INR = 10,000 INR x 0.012 = $120.
    expect(value, Money.fromMinor(12000, _usd));
  });

  test('an empty portfolio is None recorded, so the cash stands alone', () {
    expect(
      portfolioValueAt(
        holdings: const <HoldingHistory>[],
        mainCurrency: _usd,
        date: LocalDate(2026, 8, 31),
        cashAt: (LocalDate date) => Money.fromMinor(2500, _usd),
      ),
      Money.fromMinor(2500, _usd),
    );
  });

  test('the history keeps the dates oldest first', () {
    final holding = _holding(
      transactions: <InvestmentTransaction>[
        _tx(type: InvestmentTransactionType.buy, date: LocalDate(2026, 8, 1)),
      ],
    );

    final history = buildValueHistory(
      holdings: <HoldingHistory>[holding],
      mainCurrency: _usd,
      dates: <LocalDate>[LocalDate(2026, 10, 31), LocalDate(2026, 8, 31)],
      cashAt: (LocalDate date) => Money.fromMinor(5000, _usd),
      estimatedAt: (LocalDate date) => date.month == 10,
    );

    expect(history.map((PortfolioHistoryPoint p) => p.date), <LocalDate>[
      LocalDate(2026, 8, 31),
      LocalDate(2026, 10, 31),
    ]);
    expect(history.first.value, Money.fromMinor(105000, _usd));
    expect(history.first.estimated, isFalse);
    expect(history.last.estimated, isTrue);
  });
}
