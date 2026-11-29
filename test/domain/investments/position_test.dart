// SPEC 4.5, 9.4; DATABASE_DESIGN 4.4–4.6; DECISIONS `CLOSED-G03`: the
// average-cost position engine.
//
// Appendix A: VTI $38,000 value on $27,000 invested; NVDA 158 shares from work
// at $197.47; a sale's realised gain is fixed at the sale.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/position.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

Money dollars(int whole) => Money.fromMinor(whole * 100, usd);

Decimal shares(String value) => Decimal.parse(value);

InvestmentTransaction transaction({
  required InvestmentTransactionType type,
  required String securityId,
  required String quantity,
  int? amount,
  int? fees,
  int? tax,
  String? price,
  String? split,
  int day = 1,
  String account = 'brokerage',
}) =>
    InvestmentTransaction(
      id: '$type-$securityId-$day',
      type: type,
      date: LocalDate(2026, 1, day),
      accountId: account,
      securityId: securityId,
      quantity: shares(quantity),
      currency: usd,
      price: price == null ? null : shares(price),
      amount: amount == null ? null : dollars(amount),
      fees: fees == null ? null : dollars(fees),
      tax: tax == null ? null : dollars(tax),
      splitFactor: split == null ? null : shares(split),
    );

void main() {
  test('a buy sets the quantity and the cost basis', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'VTI',
          quantity: '100',
          amount: 27000,
        ),
      ],
    );
    final position = book.positions['VTI']!;
    expect(position.quantity, shares('100'));
    expect(position.costBasis, dollars(27000));
    expect(position.averageCost, shares('270'));
    expect(position.realisedGain, dollars(0));
  });

  test('a buy fee stays in the cost basis', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'VTI',
          quantity: '10',
          amount: 1000,
          fees: 5,
        ),
      ],
    );
    expect(book.positions['VTI']!.costBasis, dollars(1005));
  });

  test('a sale fixes the realised gain and reduces the cost', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'VTI',
          quantity: '100',
          amount: 27000,
        ),
        transaction(
          type: InvestmentTransactionType.sell,
          securityId: 'VTI',
          quantity: '40',
          amount: 15000,
          fees: 10,
          tax: 20,
          day: 2,
        ),
      ],
    );
    final position = book.positions['VTI']!;
    expect(position.quantity, shares('60'));
    // Cost of 40 shares at the 270 average is 10,800.
    expect(position.costBasis, dollars(16200));
    // Proceeds 15,000 less 30 fees and tax, less 10,800 cost.
    expect(position.realisedGain, dollars(4170));
    expect(book.realisedGain, dollars(4170));
  });

  test('a sale above the holding is a programmer error', () {
    expect(
      () => buildPositions(
        currency: usd,
        transactions: <InvestmentTransaction>[
          transaction(
            type: InvestmentTransactionType.buy,
            securityId: 'VTI',
            quantity: '10',
            amount: 1000,
          ),
          transaction(
            type: InvestmentTransactionType.sell,
            securityId: 'VTI',
            quantity: '11',
            amount: 2000,
            day: 2,
          ),
        ],
      ),
      throwsArgumentError,
    );
  });

  test('a split changes the quantity and keeps the cost', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'NVDA',
          quantity: '10',
          amount: 2000,
        ),
        transaction(
          type: InvestmentTransactionType.split,
          securityId: 'NVDA',
          quantity: '0',
          split: '10',
          day: 2,
        ),
      ],
    );
    final position = book.positions['NVDA']!;
    expect(position.quantity, shares('100'));
    expect(position.costBasis, dollars(2000));
  });

  test('a transfer out keeps the basis and realises nothing', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'AAPL',
          quantity: '10',
          amount: 4500,
        ),
        transaction(
          type: InvestmentTransactionType.transferOut,
          securityId: 'AAPL',
          quantity: '4',
          amount: 1800,
          day: 2,
        ),
      ],
    );
    final position = book.positions['AAPL']!;
    expect(position.quantity, shares('6'));
    expect(position.costBasis, dollars(2700));
    expect(position.realisedGain, dollars(0));
  });

  test('a dividend changes no position', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'VTI',
          quantity: '100',
          amount: 27000,
        ),
        transaction(
          type: InvestmentTransactionType.dividend,
          securityId: 'VTI',
          quantity: '0',
          amount: 410,
          day: 2,
        ),
      ],
    );
    expect(book.dividends, dollars(410));
    expect(book.positions['VTI']!.costBasis, dollars(27000));
    expect(book.realisedGain, dollars(0));
  });

  test('a vest adds shares at the vest value', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.vest,
          securityId: 'NVDA',
          quantity: '158',
          amount: 31200,
        ),
      ],
    );
    final position = book.positions['NVDA']!;
    expect(position.quantity, shares('158'));
    expect(position.costBasis, dollars(31200));
  });

  test('the Appendix A holdings give value, invested and unrealised', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'VTI',
          quantity: '100',
          amount: 27000,
        ),
        transaction(
          type: InvestmentTransactionType.vest,
          securityId: 'NVDA',
          quantity: '158',
          amount: 21900,
        ),
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'BND',
          quantity: '100',
          amount: 15600,
        ),
      ],
    );

    final vti = book.positions['VTI']!.valueAt(shares('380'))!;
    expect(vti, dollars(38000));
    expect(
      book.positions['VTI']!.unrealisedGainAt(shares('380')),
      dollars(11000),
    );

    // 158 shares at today's price of 197.47 is $31,200.26.
    final nvda = book.positions['NVDA']!.valueAt(shares('197.47'))!;
    expect(nvda, dollars(31200) + Money.fromMinor(26, usd));

    // A missing price leaves the value Missing, never zero.
    expect(book.positions['BND']!.valueAt(null), isNull);
    expect(book.positions['BND']!.unrealisedGainAt(null), isNull);
  });

  test('a sell with no recorded amount uses quantity times price', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[
        transaction(
          type: InvestmentTransactionType.buy,
          securityId: 'AAPL',
          quantity: '10',
          amount: 4500,
        ),
        transaction(
          type: InvestmentTransactionType.sell,
          securityId: 'AAPL',
          quantity: '5',
          price: '760',
          day: 2,
        ),
      ],
    );
    // Proceeds 5 x 760 = 3,800; cost 2,250 of 4,500.
    expect(book.realisedGain, dollars(1550));
    expect(book.positions['AAPL']!.costBasis, dollars(2250));
  });

  test('a mixed currency book is a programmer error', () {
    expect(
      () => buildPositions(
        currency: usd,
        transactions: <InvestmentTransaction>[
          InvestmentTransaction(
            id: 'x',
            type: InvestmentTransactionType.buy,
            date: LocalDate(2026, 1, 1),
            accountId: 'a',
            securityId: 'VTI',
            quantity: shares('1'),
            currency: Currency.eur,
            amount: Money.fromMinor(100, Currency.eur),
          ),
        ],
      ),
      throwsArgumentError,
    );
  });
}
