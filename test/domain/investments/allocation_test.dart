// X43b / X43c / X43d (SPEC 6.7; SCREENS X43b–X43d): allocation.
//
// Appendix A: investments $129,800.26 in 12 holdings and $6,000 cash. Class
// groups, market groups (cash has no market), sector groups (single stocks
// only) and currency groups. A Missing value makes the total and the shares
// Missing, never zero.

import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/domain/investments/allocation.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency usd = Currency.usd;

AllocationHolding holding(
  String symbol,
  int whole, {
  String assetClass = 'stocks',
  String market = 'Nasdaq',
  String? sector,
  String currency = 'USD',
}) =>
    AllocationHolding(
      symbol: symbol,
      value: Money.fromMinor(whole * 100, usd),
      assetClass: assetClass,
      market: market,
      sector: sector,
      currency: currency,
    );

AllocationHolding cash(int whole) => AllocationHolding(
      symbol: 'Cash',
      value: Money.fromMinor(whole * 100, usd),
      assetClass: 'cash',
      currency: 'USD',
    );

AllocationHolding missing(String symbol, {String assetClass = 'stocks'}) =>
    AllocationHolding(
      symbol: symbol,
      value: null,
      assetClass: assetClass,
      market: 'Nasdaq',
      sector: 'Technology',
      currency: 'USD',
    );

List<AllocationHolding> sample() => <AllocationHolding>[
      holding(
        'VTI',
        38200,
        assetClass: 'equityEtfs',
        market: 'NYSE',
        sector: null,
      ),
      holding('NVDA', 31200, sector: 'Technology'),
      holding('AAPL', 7600, sector: 'Technology'),
      holding('JPM', 2600, sector: 'Financials'),
      holding(
        'BND',
        15000,
        assetClass: 'bonds',
        market: 'Nasdaq',
      ),
      holding('GLD', 4800, assetClass: 'gold', market: 'NYSE'),
      cash(6000),
    ];

void main() {
  test('class groups are largest first and add to 100%', () {
    final view = allocate(
      holdings: sample(),
      grouping: AllocationGrouping.assetClass,
      mainCurrency: usd,
    );

    expect(view.total, Money.fromMinor(10540000, usd));
    final keys = <String>[for (final group in view.groups) group.key];
    expect(keys, <String>[
      'stocks',
      'equityEtfs',
      'bonds',
      'cash',
      'gold',
    ]);
    var sum = Decimal.zero;
    for (final group in view.groups) {
      expect(group.value, isNotNull);
      sum = sum + group.share!.value;
    }
    expect(sum, Decimal.fromInt(100));
    expect(view.groups.first.value, Money.fromMinor(4140000, usd));
    expect(view.holdingCount, 7);
  });

  test('cash has its own market group', () {
    final view = allocate(
      holdings: sample(),
      grouping: AllocationGrouping.market,
      mainCurrency: usd,
    );

    final keys = <String>[for (final group in view.groups) group.key];
    expect(keys, contains(allocationCashMarket));
    final cashGroup = view.groups.firstWhere(
      (group) => group.key == allocationCashMarket,
    );
    expect(cashGroup.symbols, <String>['Cash']);
    expect(cashGroup.value, Money.fromMinor(600000, usd));
  });

  test('a sector view keeps single stocks and names the unknown sector', () {
    final view = allocate(
      holdings: <AllocationHolding>[
        ...sample(),
        holding('TSLA', 1000, sector: null),
      ],
      grouping: AllocationGrouping.sector,
      mainCurrency: usd,
    );

    expect(view.total, Money.fromMinor(4240000, usd));
    final keys = <String>[for (final group in view.groups) group.key];
    expect(keys, <String>[
      'Technology',
      'Financials',
      allocationSectorNotRecorded,
    ]);
    expect(view.holdingCount, 4);
    expect(
      view.groups
          .firstWhere(
            (group) => group.key == allocationSectorNotRecorded,
          )
          .symbols,
      <String>['TSLA'],
    );
  });

  test('a currency view groups by the security currency', () {
    final view = allocate(
      holdings: <AllocationHolding>[
        holding('VTI', 100),
        holding('0050', 50, market: 'TWSE', currency: 'TWD'),
        cash(25),
      ],
      grouping: AllocationGrouping.currency,
      mainCurrency: usd,
    );

    final keys = <String>[for (final group in view.groups) group.key];
    expect(keys, <String>[
      'USD',
      'TWD',
    ]);
  });

  test('a Missing value makes the total and every share Missing', () {
    final view = allocate(
      holdings: <AllocationHolding>[
        holding('NVDA', 31200, sector: 'Technology'),
        missing('AAPL', assetClass: 'bonds'),
      ],
      grouping: AllocationGrouping.assetClass,
      mainCurrency: usd,
    );

    expect(view.total, isNull);
    expect(view.isMissing, isTrue);
    final shares = <Percent?>[for (final group in view.groups) group.share];
    expect(shares, <Percent?>[null, null]);
    expect(view.groups.last.key, 'bonds');
  });

  test('no holdings give an empty view', () {
    final view = allocate(
      holdings: const <AllocationHolding>[],
      grouping: AllocationGrouping.assetClass,
      mainCurrency: usd,
    );

    expect(view.isEmpty, isTrue);
    expect(view.total, Money.zero(usd));
    expect(view.isMissing, isFalse);
    expect(view.largest, isNull);
  });

  test('equal values order by key', () {
    final view = allocate(
      holdings: <AllocationHolding>[
        holding('A', 100, assetClass: 'stocks', sector: 'Zeta'),
        holding('B', 100, assetClass: 'gold', sector: 'Alpha'),
      ],
      grouping: AllocationGrouping.assetClass,
      mainCurrency: usd,
    );

    final keys = <String>[for (final group in view.groups) group.key];
    expect(keys, <String>[
      'gold',
      'stocks',
    ]);
    expect(view.largest!.key, 'gold');
  });
}
