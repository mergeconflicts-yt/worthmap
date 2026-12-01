// X43b / X43c / X43d (SPEC 6.7): the read model of the allocation screen.
//
// The prepared investments view becomes one allocation. The cash row of a
// brokerage account is its own class and market group.

import 'package:contour/domain/investments/allocation.dart';
import 'package:contour/features/investments/allocation_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'portfolio_golden_view.dart';

void main() {
  test('the class allocation keeps every holding', () {
    final view = portfolioGoldenView();
    final allocation = allocationFor(view, AllocationGrouping.assetClass);

    expect(allocation.holdingCount, view.holdings.length);
    var total = 0;
    for (final holding in view.holdings) {
      total += holding.value?.minor ?? 0;
    }
    expect(allocation.total!.minor, total);
    expect(allocation.largest!.key, 'equityEtfs');
  });

  test('the market allocation groups cash on its own', () {
    final allocation = allocationFor(
      portfolioGoldenView(),
      AllocationGrouping.market,
    );

    final cash = allocation.groups.firstWhere(
      (group) => group.key == allocationCashMarket,
    );
    expect(cash.symbols, <String>['Cash']);
  });

  test('the sector allocation keeps single stocks only', () {
    final view = portfolioGoldenView();
    final allocation = allocationFor(view, AllocationGrouping.sector);

    expect(
      allocation.holdingCount,
      view.holdings.where((holding) => holding.assetClass == 'stocks').length,
    );
    expect(
      allocation.groups.any(
        (group) => group.key == 'equityEtfs',
      ),
      isFalse,
    );
  });
}
