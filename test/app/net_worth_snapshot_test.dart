// SPEC 4.7: one net worth snapshot at a date.
import 'package:contour/app/net_worth_snapshot.dart';
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/data/repositories/investments.dart';
import 'package:contour/data/repositories/portfolio.dart';
import 'package:contour/data/repositories/prices.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;
final LocalDate _date = LocalDate(2026, 10, 13);

PortfolioHoldingRead _holding({
  String symbol = 'VTI',
  String currency = 'USD',
  String quantity = '10',
  String price = '120',
  bool withQuote = true,
}) {
  return PortfolioHoldingRead(
    holdingId: 'hold-$symbol',
    accountId: 'account-broker',
    security: SecurityRow(
      id: 'sec-$symbol',
      symbol: symbol,
      exchange: 'US',
      name: symbol,
      currency: currency,
      type: 'stock',
      assetClass: 'stocks',
    ),
    transactions: <InvestmentTransactionRow>[
      InvestmentTransactionRow(
        id: 'trade-$symbol',
        holdingId: 'hold-$symbol',
        date: '2026-01-02',
        type: 'buy',
        quantityDecimal: quantity,
        currency: currency,
        priceDecimal: '100',
      ),
    ],
    quote: withQuote
        ? ManualQuoteRow(
            id: 'quote-$symbol',
            securityId: 'sec-$symbol',
            date: _date.toString(),
            priceDecimal: price,
            currency: currency,
            basis: 'unadjusted',
            source: 'manual',
          )
        : null,
  );
}

void main() {
  test('accounts and holdings are valued in the main currency', () {
    final snapshot = prepareNetWorthSnapshot(
      date: _date,
      mainCurrency: _usd,
      accounts: <SnapshotAccountRead>[
        const SnapshotAccountRead(
          id: 'account-checking',
          name: 'Checking',
          kind: SnapshotItemKind.cash,
          currencyCode: 'USD',
          balanceMinor: 100000,
        ),
        const SnapshotAccountRead(
          id: 'account-card',
          name: 'Visa card',
          kind: SnapshotItemKind.card,
          currencyCode: 'USD',
          balanceMinor: -20000,
        ),
        SnapshotAccountRead(
          id: 'account-eur',
          name: 'Savings',
          kind: SnapshotItemKind.cash,
          currencyCode: 'EUR',
          balanceMinor: 50000,
          rateToMain: Decimal.parse('1.1'),
        ),
      ],
      holdings: <PortfolioHoldingRead>[_holding()],
    );

    expect(snapshot.isComplete, isTrue);
    // 1,000 + 500 EUR x 1.1 (550) + 10 x 120 (1,200); the card owes 200.
    expect(snapshot.assetsMinor, 275000);
    expect(snapshot.liabilitiesMinor, 20000);
    expect(snapshot.totalMinor, 255000);
  });

  test('a holding without a quote makes the total Missing', () {
    final snapshot = prepareNetWorthSnapshot(
      date: _date,
      mainCurrency: _usd,
      accounts: const <SnapshotAccountRead>[],
      holdings: <PortfolioHoldingRead>[_holding(withQuote: false)],
    );

    expect(snapshot.isComplete, isFalse);
    expect(snapshot.totalMinor, isNull);
    expect(snapshot.items.single.mainMinor, isNull);
  });

  test('a foreign account without a rate is Missing, never a number', () {
    final snapshot = prepareNetWorthSnapshot(
      date: _date,
      mainCurrency: _usd,
      accounts: const <SnapshotAccountRead>[
        SnapshotAccountRead(
          id: 'account-eur',
          name: 'Savings',
          kind: SnapshotItemKind.cash,
          currencyCode: 'EUR',
          balanceMinor: 50000,
        ),
      ],
      holdings: const <PortfolioHoldingRead>[],
    );

    expect(snapshot.items.single.mainMinor, isNull);
    expect(snapshot.totalMinor, isNull);
  });

  test('a sale after the snapshot date is not held yet', () {
    final holding = PortfolioHoldingRead(
      holdingId: 'hold-VTI',
      accountId: 'account-broker',
      security: _holding().security,
      transactions: <InvestmentTransactionRow>[
        ..._holding().transactions,
        const InvestmentTransactionRow(
          id: 'trade-sell',
          holdingId: 'hold-VTI',
          date: '2026-11-01',
          type: 'sell',
          quantityDecimal: '10',
          currency: 'USD',
          priceDecimal: '130',
        ),
      ],
      quote: _holding().quote,
    );

    final snapshot = prepareNetWorthSnapshot(
      date: _date,
      mainCurrency: _usd,
      accounts: const <SnapshotAccountRead>[],
      holdings: <PortfolioHoldingRead>[holding],
    );

    expect(snapshot.items.single.quantity, Decimal.fromInt(10));
    expect(snapshot.items.single.mainMinor, 120000);
  });
}
