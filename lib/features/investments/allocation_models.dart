// X43b / X43c / X43d (SPEC 6.7; SCREENS X43b–X43d; flow F11): the read model
// of the allocation screen.
//
// The screen reads one prepared investments view and groups it by class,
// market, sector or currency. Every group keeps its whole-percent share from
// `Percent.split`; a Missing value makes the total and the shares Missing,
// never zero (SPEC 4.3).

import '../../domain/investments/allocation.dart';
import 'portfolio_models.dart';

/// The allocation of [view] by [grouping].
///
/// The cash row of an investment account is its own class and market group;
/// it keeps the currency of the account.
AllocationView allocationFor(
  PortfolioView view,
  AllocationGrouping grouping,
) =>
    allocate(
      holdings: <AllocationHolding>[
        for (final holding in view.holdings)
          AllocationHolding(
            symbol: holding.symbol,
            value: holding.value,
            assetClass: holding.assetClass,
            market: holding.exchange,
            sector: holding.sector,
            currency: holding.currencyCode,
          ),
      ],
      grouping: grouping,
      mainCurrency: view.mainCurrency,
    );
