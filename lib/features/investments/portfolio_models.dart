// X43 (SPEC 6.7, 4.5; SCREENS X43; flow F11): the read model of the
// investments hub.
//
// The screen reads one prepared view. The view carries the value and its
// today's change, the holdings the filters keep, the currency split and the
// facts. Every number is exact: money in minor units, shares and percentages
// from `Percent`. A value that is not known is null and shows Missing, never
// zero (SPEC 4.9).

import 'package:decimal/decimal.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../core/percent.dart';
import '../../domain/investments/value_history.dart';
import '../../domain/returns/returns.dart';

/// SCREENS X43: the period control of the hero.
enum PortfolioPeriod { oneDay, oneMonth, oneYear, all }

/// One period change: the amount and the percentage of the period start.
final class PeriodChange {
  const PeriodChange({required this.amount, this.percent});

  final Money amount;

  /// The time-weighted return for the period, or null when the engine cannot
  /// compute one. The amount stays known, so the screen never hides a number
  /// it has (`X43-PERIOD-HISTORY`).
  final Percent? percent;
}

/// One holding row in the list view.
final class PortfolioHoldingView {
  const PortfolioHoldingView({
    required this.symbol,
    required this.name,
    required this.assetClass,
    required this.value,
    this.currencyCode = 'USD',
    this.todayChange,
    this.todayPercent,
    this.sector,
    this.exchange = '',
    this.accountId = '',
    this.accountName,
    this.holdingId = '',
  });

  final String symbol;
  final String name;

  /// SPEC 6.7: the class that the badge colour and monogram use.
  final String assetClass;

  /// SPEC 4.5: the security's currency, or the account currency for cash.
  final String currencyCode;

  /// The value in the main currency, or null when Missing.
  final Money? value;

  /// The signed change today, or null when no previous price is known.
  final Money? todayChange;
  final Percent? todayPercent;

  /// SPEC 6.7: the recorded sector, or null when it is not recorded. A fund
  /// is not split into the sectors inside it.
  final String? sector;

  /// The listing venue, or empty for cash.
  final String exchange;

  /// The account that holds the row.
  final String accountId;
  final String? accountName;

  /// The holding record, or empty for an account's cash row.
  final String holdingId;
}

/// SCREENS X43: the grouping of the holdings card.
enum PortfolioGrouping { holdings, sectors, markets }

/// SCREENS X43: the supported list sorts. Gain and Invested stay unavailable
/// until the read carries them per holding.
enum PortfolioHoldingSort { value, gainPercent }

/// SCREENS X43: the list order.
enum PortfolioHoldingOrder { highest, lowest }

/// SCREENS X43: the "Filters and sort" choices the holdings card applies.
final class PortfolioHoldingFilter {
  const PortfolioHoldingFilter({
    this.grouping = PortfolioGrouping.holdings,
    this.accountId,
    this.assetClass,
    this.sort = PortfolioHoldingSort.value,
    this.order = PortfolioHoldingOrder.highest,
    this.firstFive = false,
  });

  final PortfolioGrouping grouping;
  final String? accountId;
  final String? assetClass;
  final PortfolioHoldingSort sort;
  final PortfolioHoldingOrder order;
  final bool firstFive;

  /// True when a filter choice is not its default. The group menu is a view,
  /// not a filter, so it does not set the filter dot or the share wording.
  bool get isFiltered =>
      accountId != null ||
      assetClass != null ||
      sort != PortfolioHoldingSort.value ||
      order != PortfolioHoldingOrder.highest ||
      firstFive;

  /// True when every choice is the default, including the grouping.
  bool get isDefault => grouping == PortfolioGrouping.holdings && !isFiltered;

  PortfolioHoldingFilter copyWith({
    PortfolioGrouping? grouping,
    String? Function()? accountId,
    String? Function()? assetClass,
    PortfolioHoldingSort? sort,
    PortfolioHoldingOrder? order,
    bool? firstFive,
  }) {
    return PortfolioHoldingFilter(
      grouping: grouping ?? this.grouping,
      accountId: accountId == null ? this.accountId : accountId(),
      assetClass: assetClass == null ? this.assetClass : assetClass(),
      sort: sort ?? this.sort,
      order: order ?? this.order,
      firstFive: firstFive ?? this.firstFive,
    );
  }
}

/// SCREENS X43: one bubble, tile or row group of the holdings card.
final class PortfolioHoldingGroup {
  const PortfolioHoldingGroup({
    required this.key,
    required this.label,
    required this.holdings,
    required this.value,
    required this.change,
    required this.changePercent,
    required this.share,
  });

  /// A stable identity: the symbol, the sector, the exchange or "cash".
  final String key;

  /// The recorded sector or exchange. Null for a holding group, cash and a
  /// holding with no recorded sector; the screen names those with l10n.
  final String? label;

  final List<PortfolioHoldingView> holdings;

  /// The value the group keeps, or null when a holding in it is Missing.
  final Money? value;

  /// The signed change today, or null when a holding in it is Missing.
  final Money? change;
  final Percent? changePercent;

  /// The share of the kept value by largest remainder, or null when the
  /// total is Missing.
  final Percent? share;
}

/// One repeating investment rule or scheduled vest (SCREENS X43).
final class PortfolioRegularView {
  const PortfolioRegularView({
    required this.name,
    required this.currency,
    this.amountMinor,
    this.date,
  });

  final String name;
  final String currency;
  final int? amountMinor;

  /// The next expected date, or null when the rule has no date in the
  /// horizon.
  final LocalDate? date;
}

/// One currency group of the value.
final class PortfolioCurrencyView {
  const PortfolioCurrencyView({
    required this.code,
    required this.value,
    required this.share,
  });

  final String code;
  final Money value;
  final Percent share;
}

/// One point of the hero line: a session time and the value at that time.
final class PortfolioPoint {
  const PortfolioPoint({required this.label, required this.amount});

  /// The axis label, for example "9:30 AM".
  final String label;

  /// The value at that time, or null when Missing.
  final Money? amount;
}

/// X43: the prepared investments hub.
final class PortfolioView {
  const PortfolioView({
    required this.mainCurrency,
    required this.holdings,
    required this.currencies,
    this.value,
    this.valueMissing = false,
    this.valueEstimated = false,
    this.todayChange,
    this.todayPercent,
    this.unrealised,
    this.unrealisedPercent,
    this.realisedThisYear,
    this.year,
    this.largestSymbol,
    this.largestShare,
    this.priceDate,
    this.investedMissing = true,
    this.regularInvestments = const <PortfolioRegularView>[],
    this.heroSeries = const <PortfolioPoint>[],
    this.history = const <PortfolioHistoryPoint>[],
    this.flows = const <ReturnFlow>[],
  });

  final Currency mainCurrency;

  /// The value of every held holding and the cash in investment accounts.
  final Money? value;

  /// A held holding or the cash is Missing: the total is Missing.
  final bool valueMissing;

  /// SPEC 4.9: an old price or an earlier rate.
  final bool valueEstimated;

  /// The change today, or null when Missing.
  final Money? todayChange;
  final Percent? todayPercent;

  /// SPEC 4.5: value less invested. Null until the cost basis is known in the
  /// main currency.
  final Money? unrealised;
  final Percent? unrealisedPercent;

  /// SPEC 4.5: realised gain this year.
  final Money? realisedThisYear;

  /// The year of [realisedThisYear] and [largestShare]'s headings.
  final int? year;

  /// The largest holding by value, or null when the value is Missing or empty.
  final String? largestSymbol;
  final Percent? largestShare;

  /// The newest local quote date; the header names it.
  final LocalDate? priceDate;

  /// True while Invested and Unrealised are not known in the main currency.
  final bool investedMissing;

  final List<PortfolioHoldingView> holdings;
  final List<PortfolioCurrencyView> currencies;

  /// The repeating investment rules (`REGULAR-INVEST`).
  final List<PortfolioRegularView> regularInvestments;

  /// The hero line for the chosen period. Empty until the app records a value
  /// history (`X43-PERIOD-HISTORY`); the demo seeds a 1D session.
  final List<PortfolioPoint> heroSeries;

  /// The value at month ends and today, oldest first (`X43-PERIOD-HISTORY`).
  final List<PortfolioHistoryPoint> history;

  /// The external money in and out of the investment accounts, signed for the
  /// investor (a deposit is negative, SPEC 13.12).
  final List<ReturnFlow> flows;

  /// SPEC 6.7: the number of holdings with shares.
  int get heldCount => holdings.length;

  bool get isEmpty => holdings.isEmpty && !valueMissing;

  /// SCREENS X43: the hero change for [period].
  ///
  /// 1D is today's recorded change. A longer period needs two history points:
  /// the change is closing less opening less money put in, and the percent is
  /// the cumulative time-weighted return of the same period (SPEC 4.5, 13.12).
  PeriodChange? changeFor(PortfolioPeriod period) {
    if (period == PortfolioPeriod.oneDay) {
      final amount = todayChange;
      final percent = todayPercent;
      if (amount == null || percent == null) {
        return null;
      }
      return PeriodChange(amount: amount, percent: percent);
    }
    if (history.length < 2) {
      return null;
    }
    final end = history.last;
    final start = _startFor(period, end.date);
    if (start == null || start.date.compareTo(end.date) == 0) {
      return null;
    }
    final opening = start.value;
    final closing = end.value;
    if (opening == null || closing == null) {
      return null;
    }
    final inPeriod = <ReturnFlow>[
      for (final flow in flows)
        if (flow.date.compareTo(start.date) > 0 &&
            flow.date.compareTo(end.date) <= 0)
          flow,
    ];
    var net = Money.zero(mainCurrency);
    for (final flow in inPeriod) {
      net = net + flow.amount;
    }
    final amount = closing - opening + net;
    Percent? percent;
    try {
      percent = calculateReturns(
        ReturnsRequest(
          start: start.date,
          end: end.date,
          currency: mainCurrency,
          openingValue: opening,
          closingValue: closing,
          flows: inPeriod,
        ),
      ).cumulativeTwr.percent;
    } on Object {
      percent = null;
    }
    return PeriodChange(amount: amount, percent: percent);
  }

  /// The history points [period] draws, oldest first, ending today.
  ///
  /// 1D keeps the session series: a day is recorded by the demo or by a price
  /// session, not by the month-end history. A longer period with fewer than
  /// two points draws no line.
  List<PortfolioHistoryPoint> pointsFor(PortfolioPeriod period) {
    if (period == PortfolioPeriod.oneDay) {
      return const <PortfolioHistoryPoint>[];
    }
    if (history.length < 2) {
      return const <PortfolioHistoryPoint>[];
    }
    final end = history.last;
    final start = _startFor(period, end.date);
    if (start == null) {
      return const <PortfolioHistoryPoint>[];
    }
    return <PortfolioHistoryPoint>[
      for (final point in history)
        if (point.date.compareTo(start.date) >= 0) point,
    ];
  }

  /// The closest history point at least the period back, so a 1M window
  /// covers one month rather than the whole history.
  PortfolioHistoryPoint? _startFor(
    PortfolioPeriod period,
    LocalDate end,
  ) {
    if (period == PortfolioPeriod.all) {
      return history.first;
    }
    final months = period == PortfolioPeriod.oneMonth
        ? 1
        : period == PortfolioPeriod.oneYear
            ? 12
            : 60;
    PortfolioHistoryPoint? best;
    for (final point in history.reversed) {
      final back =
          (end.year - point.date.year) * 12 + (end.month - point.date.month);
      if (back >= months) {
        best = point;
        break;
      }
    }
    return best ?? history.first;
  }
}

/// SCREENS X43: the change percent of a value and its signed change, or null
/// when the start is zero or Missing.
Percent? portfolioChangePercent(Money? value, Money? change) {
  if (value == null || change == null) {
    return null;
  }
  final previous = value - change;
  if (previous.isZero) {
    return null;
  }
  return Percent.fromFraction(
    (change.toDecimal() / previous.toDecimal())
        .toDecimal(scaleOnInfinitePrecision: 12),
  );
}

/// SCREENS X43: the stable key of the sector group for holdings with no
/// recorded sector.
const String portfolioMissingSectorKey = '__missing_sector__';

/// SCREENS X43: the stable key of the cash group in the Markets view.
const String portfolioCashKey = '__cash__';

/// SCREENS X43: the holdings the filter keeps, in the read order.
List<PortfolioHoldingView> filteredPortfolioHoldings(
  List<PortfolioHoldingView> holdings,
  PortfolioHoldingFilter filter,
) {
  return <PortfolioHoldingView>[
    for (final holding in holdings)
      if ((filter.accountId == null || holding.accountId == filter.accountId) &&
          (filter.assetClass == null ||
              holding.assetClass == filter.assetClass))
        holding,
  ];
}

/// SCREENS X43: the groups of the holdings card, sorted, counted and shared.
///
/// The count applies before the shares, so the shares are of the value shown.
/// A group with a Missing value keeps a null value, change and share; the
/// screen shows Missing, never zero.
List<PortfolioHoldingGroup> portfolioHoldingGroups(
  PortfolioView view,
  PortfolioHoldingFilter filter,
) {
  final byKey = <String, List<PortfolioHoldingView>>{};
  for (final holding in filteredPortfolioHoldings(view.holdings, filter)) {
    final key = switch (filter.grouping) {
      PortfolioGrouping.holdings => holding.symbol,
      PortfolioGrouping.sectors => holding.sector ?? portfolioMissingSectorKey,
      PortfolioGrouping.markets =>
        holding.assetClass == 'cash' ? portfolioCashKey : holding.exchange,
    };
    byKey.putIfAbsent(key, () => <PortfolioHoldingView>[]).add(holding);
  }

  final groups = <PortfolioHoldingGroup>[
    for (final entry in byKey.entries)
      _group(view.mainCurrency, filter.grouping, entry.key, entry.value),
  ]..sort((a, b) => _compareGroups(a, b, filter));

  final visible =
      filter.firstFive && groups.length > 5 ? groups.sublist(0, 5) : groups;
  return _withShares(visible, view.mainCurrency);
}

PortfolioHoldingGroup _group(
  Currency mainCurrency,
  PortfolioGrouping grouping,
  String key,
  List<PortfolioHoldingView> holdings,
) {
  Money? value;
  Money? change;
  var valueMissing = false;
  var changeMissing = false;
  var valueTotal = Money.zero(mainCurrency);
  var changeTotal = Money.zero(mainCurrency);
  var allCash = true;
  for (final holding in holdings) {
    final item = holding.value;
    if (item == null) {
      valueMissing = true;
    } else {
      valueTotal = valueTotal + item;
    }
    final delta = holding.todayChange;
    if (delta == null) {
      // Cash has no previous price and no change (SCREENS X43).
      if (holding.assetClass != 'cash') {
        changeMissing = true;
      }
    } else {
      changeTotal = changeTotal + delta;
    }
    if (holding.assetClass != 'cash') {
      allCash = false;
    }
  }
  if (!valueMissing) {
    value = valueTotal;
  }
  if (!changeMissing) {
    change = changeTotal;
  }
  final previous = value == null || change == null ? null : value - change;
  final percent = allCash || previous == null || previous.isZero
      ? null
      : Percent.fromFraction(
          (change!.toDecimal() / previous.toDecimal())
              .toDecimal(scaleOnInfinitePrecision: 12),
        );

  final label = switch (grouping) {
    PortfolioGrouping.holdings => key,
    PortfolioGrouping.sectors =>
      key == portfolioMissingSectorKey ? null : holdings.first.sector,
    PortfolioGrouping.markets =>
      key == portfolioCashKey ? null : holdings.first.exchange,
  };

  return PortfolioHoldingGroup(
    key: key,
    label: label,
    holdings: holdings,
    value: value,
    change: change,
    changePercent: percent,
    share: null,
  );
}

int _compareGroups(
  PortfolioHoldingGroup a,
  PortfolioHoldingGroup b,
  PortfolioHoldingFilter filter,
) {
  final Decimal? left = filter.sort == PortfolioHoldingSort.value
      ? a.value?.toDecimal()
      : a.changePercent?.value;
  final Decimal? right = filter.sort == PortfolioHoldingSort.value
      ? b.value?.toDecimal()
      : b.changePercent?.value;
  if (left == null && right == null) {
    return a.key.compareTo(b.key);
  }
  // A Missing value is always last, in either order (SPEC 4.3).
  if (left == null) {
    return 1;
  }
  if (right == null) {
    return -1;
  }
  final order = filter.order == PortfolioHoldingOrder.highest ? -1 : 1;
  final compared = left.compareTo(right) * order;
  return compared != 0 ? compared : a.key.compareTo(b.key);
}

List<PortfolioHoldingGroup> _withShares(
  List<PortfolioHoldingGroup> groups,
  Currency mainCurrency,
) {
  if (groups.isEmpty || groups.any((group) => group.value == null)) {
    return groups;
  }
  final shares = Percent.split(
    <Decimal>[for (final group in groups) group.value!.toDecimal()],
    scale: 1,
  );
  return <PortfolioHoldingGroup>[
    for (var i = 0; i < groups.length; i++)
      PortfolioHoldingGroup(
        key: groups[i].key,
        label: groups[i].label,
        holdings: groups[i].holdings,
        value: groups[i].value,
        change: groups[i].change,
        changePercent: groups[i].changePercent,
        share: shares[i],
      ),
  ];
}
