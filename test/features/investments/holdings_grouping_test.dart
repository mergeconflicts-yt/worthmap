// X43 (SPEC 6.7; SCREENS X43): the holdings grouping, sort and shares.
//
// The card groups by holding, sector or market. Filters apply to every
// grouping; the count applies before the shares, so the shares are of the
// value shown. A Missing value is last in either order and its share is
// Missing, never zero.

import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/features/investments/portfolio_models.dart';
import 'package:flutter_test/flutter_test.dart';

Money _usd(int whole) => Money.fromMinor(whole * 100, Currency.usd);

PortfolioHoldingView _holding({
  required String symbol,
  required String assetClass,
  required int? value,
  int? change,
  String? sector,
  String exchange = 'US',
  String accountId = 'brokerage',
  String? accountName = 'Brokerage',
}) {
  return PortfolioHoldingView(
    symbol: symbol,
    name: symbol,
    assetClass: assetClass,
    value: value == null ? null : _usd(value),
    todayChange: change == null ? null : _usd(change),
    sector: sector,
    exchange: exchange,
    accountId: accountId,
    accountName: accountName,
  );
}

PortfolioView _view({bool missingValue = false}) {
  return PortfolioView(
    mainCurrency: Currency.usd,
    value: _usd(500),
    holdings: <PortfolioHoldingView>[
      _holding(
        symbol: 'NVDA',
        assetClass: 'stocks',
        value: 300,
        change: 60,
        sector: 'Technology',
      ),
      _holding(
        symbol: 'JPM',
        assetClass: 'stocks',
        value: 100,
        change: -10,
        sector: 'Financials',
      ),
      _holding(
        symbol: 'FLEXI',
        assetClass: 'mutualFunds',
        value: missingValue ? null : 60,
        change: 6,
        exchange: 'NSE',
        accountId: 'employer',
        accountName: 'Employer shares',
      ),
      _holding(
        symbol: 'Cash',
        assetClass: 'cash',
        value: 40,
        exchange: '',
      ),
    ],
    currencies: const <PortfolioCurrencyView>[],
  );
}

void main() {
  test('the default grouping is one group per holding, largest first', () {
    final groups = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(),
    );

    expect(groups.map((group) => group.key), <String>[
      'NVDA',
      'JPM',
      'FLEXI',
      'Cash',
    ]);
    expect(groups.first.value, _usd(300));
    expect(groups.first.change, _usd(60));
    expect(groups.first.share!.value.toString(), '60');
  });

  test('sectors group single stocks and keep the rest Not recorded', () {
    final groups = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(grouping: PortfolioGrouping.sectors),
    );

    final technology = groups.firstWhere(
      (group) => group.key == 'Technology',
    );
    expect(technology.value, _usd(300));
    expect(technology.holdings.single.symbol, 'NVDA');

    final missing = groups.firstWhere(
      (group) => group.key == portfolioMissingSectorKey,
    );
    expect(missing.label, isNull);
    expect(
      missing.holdings.map((holding) => holding.symbol),
      <String>['FLEXI', 'Cash'],
    );
  });

  test('markets group by exchange and give cash its own group', () {
    final groups = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(grouping: PortfolioGrouping.markets),
    );

    expect(groups.map((group) => group.key), <String>[
      'US',
      'NSE',
      portfolioCashKey,
    ]);
    expect(groups.last.holdings.single.assetClass, 'cash');
  });

  test('an asset filter applies to every grouping', () {
    final groups = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(
        grouping: PortfolioGrouping.sectors,
        assetClass: 'stocks',
      ),
    );

    expect(groups.map((group) => group.key), <String>[
      'Technology',
      'Financials',
    ]);
    expect(groups.first.holdings.single.symbol, 'NVDA');
  });

  test('an account filter keeps the rows of one account', () {
    final groups = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(accountId: 'employer'),
    );

    expect(groups.single.key, 'FLEXI');
  });

  test('the gain percent sort puts cash last and the order flips', () {
    final highest = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(sort: PortfolioHoldingSort.gainPercent),
    );
    expect(highest.last.key, 'Cash');
    expect(highest.first.key, 'NVDA');

    final lowest = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(
        sort: PortfolioHoldingSort.gainPercent,
        order: PortfolioHoldingOrder.lowest,
      ),
    );
    expect(lowest.first.key, 'JPM');
    expect(lowest.last.key, 'Cash');
  });

  test('First 5 counts before the shares, and the shares add to 100', () {
    final groups = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(firstFive: true),
    );

    expect(groups.length, 4);
    final total = groups.fold<double>(
      0,
      (sum, group) => sum + group.share!.value.toDouble(),
    );
    expect(total, closeTo(100, 0.01));
  });

  test('a Missing value makes the group value and share Missing', () {
    final groups = portfolioHoldingGroups(
      _view(missingValue: true),
      const PortfolioHoldingFilter(),
    );

    final flexi = groups.firstWhere((group) => group.key == 'FLEXI');
    expect(flexi.value, isNull);
    expect(groups.every((group) => group.share == null), isTrue);
  });

  test('the change percent uses the period start', () {
    final percent = portfolioChangePercent(_usd(110), _usd(10));
    expect(percent, isNotNull);
    expect(percent!.value.toString(), '10');
    expect(portfolioChangePercent(_usd(0), _usd(0)), isNull);
    expect(portfolioChangePercent(null, _usd(10)), isNull);
  });

  test('the default filter has no summary and no dot', () {
    const filter = PortfolioHoldingFilter();
    expect(filter.isDefault, isTrue);
    expect(
      filter.copyWith(grouping: PortfolioGrouping.sectors).isDefault,
      isFalse,
    );
    expect(filter.copyWith(firstFive: true).isDefault, isFalse);
    expect(
      filter.copyWith(grouping: PortfolioGrouping.sectors).isFiltered,
      isFalse,
    );
  });

  test('Percent is the only share type the grouping returns', () {
    final groups = portfolioHoldingGroups(
      _view(),
      const PortfolioHoldingFilter(),
    );
    expect(
      groups.map((group) => group.share),
      everyElement(isA<Percent>()),
    );
  });
}
