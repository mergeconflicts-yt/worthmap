// SPEC 4.5, 9.4; SCREENS X44; DECISIONS `X44-LOTS-BASIS`: a share-plan
// purchase is an acquisition.
//
// The schema stores `esppPurchase` as a transaction kind. It buys shares at the
// plan price, so it adds quantity and cost basis and it belongs to the
// "Purchase plan" origin of X44. The plan discount is not modelled here: the
// recorded price is the cost.

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/investments/invested.dart';
import 'package:contour/domain/investments/position.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

InvestmentTransaction purchase({int fees = 0}) => InvestmentTransaction(
      id: 'espp-1',
      type: InvestmentTransactionType.esppPurchase,
      date: LocalDate(2026, 8, 20),
      accountId: 'brokerage',
      securityId: 'NVDA',
      quantity: Decimal.fromInt(10),
      currency: usd,
      price: Decimal.parse('95.00'),
      fees: fees == 0 ? null : Money.fromMinor(fees, usd),
    );

void main() {
  test('a share-plan purchase adds the shares and the cost', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[purchase()],
    );
    final position = book.positions['NVDA']!;
    expect(position.quantity, Decimal.fromInt(10));
    expect(position.costBasis, Money.fromMinor(95000, usd));
  });

  test('fees stay in the cost of a share-plan purchase', () {
    final book = buildPositions(
      currency: usd,
      transactions: <InvestmentTransaction>[purchase(fees: 500)],
    );
    expect(book.positions['NVDA']!.costBasis, Money.fromMinor(95500, usd));
  });

  test('the invested cost counts a share-plan purchase', () {
    final invested = investedInMain(
      transactions: <InvestmentTransaction>[purchase()],
      mainCurrency: usd,
      year: 2026,
      rateOn: (Currency currency, LocalDate date) => null,
    );
    expect(invested.invested, Money.fromMinor(95000, usd));
    expect(invested.realisedAllTime, Money.zero(usd));
  });
}
