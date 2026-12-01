// X43b / X43c / X43d (SPEC 6.7; SCREENS X43b–X43d; flow F11): allocation.
//
// One set of holdings is grouped by class, market, sector or currency. Each
// group carries its value, its whole-percent share and its holdings. The
// shares come from `Percent.split`, so they add to exactly 100%. A holding
// with a Missing value makes the total and every share Missing, never zero
// (SPEC 4.3).
library;

import 'package:decimal/decimal.dart';

import '../../core/money.dart';
import '../../core/percent.dart';

/// SCREENS X43b–X43d: the group control.
enum AllocationGrouping { assetClass, market, sector, currency }

/// One holding as the grouping reads it.
final class AllocationHolding {
  const AllocationHolding({
    required this.symbol,
    required this.value,
    required this.assetClass,
    this.market = '',
    this.sector,
    this.currency = '',
  });

  final String symbol;

  /// The value in the main currency, or null when Missing.
  final Money? value;

  /// SPEC 6.7: the class key of the security, or `cash` for cash.
  final String assetClass;

  /// The recorded venue, or empty for cash.
  final String market;

  /// The recorded sector, or null when it is not recorded.
  final String? sector;
  final String currency;
}

/// One group of the allocation.
final class AllocationGroup {
  const AllocationGroup({
    required this.key,
    required this.value,
    required this.share,
    required this.symbols,
  });

  /// The group key: the class key, the venue, the sector or the currency.
  final String key;

  /// The value in the main currency, or null when Missing.
  final Money? value;

  /// The whole-percent share, or null when Missing.
  final Percent? share;

  /// The holding symbols in the group, in input order.
  final List<String> symbols;
}

/// The allocation of one grouping.
final class AllocationView {
  const AllocationView({
    required this.grouping,
    required this.total,
    required this.groups,
    required this.holdingCount,
  });

  final AllocationGrouping grouping;

  /// The sum of the group values, or null when a group is Missing.
  final Money? total;

  /// Largest value first; a Missing value comes last.
  final List<AllocationGroup> groups;

  /// The number of holdings the grouping keeps.
  final int holdingCount;

  bool get isEmpty => groups.isEmpty;
  bool get isMissing => total == null && groups.isNotEmpty;

  /// The largest group, or null when there is none.
  AllocationGroup? get largest => groups.isEmpty ? null : groups.first;
}

/// The sector key of a holding with no recorded sector.
const String allocationSectorNotRecorded = '__not_recorded__';

/// The market key of cash. Cash has no venue (SCREENS X43b).
const String allocationCashMarket = 'cash';

/// SPEC 6.7: group [holdings] by [grouping].
///
/// A sector view keeps single stocks only; a fund is never split into the
/// sectors inside it, because those holdings are not recorded (SCREENS X43d).
/// The groups are ordered by value, largest first.
AllocationView allocate({
  required List<AllocationHolding> holdings,
  required AllocationGrouping grouping,
  required Currency mainCurrency,
}) {
  final kept = <AllocationHolding>[
    for (final holding in holdings)
      if (grouping != AllocationGrouping.sector ||
          holding.assetClass == 'stocks')
        holding,
  ];

  final byKey = <String, List<AllocationHolding>>{};
  for (final holding in kept) {
    final key = _keyOf(holding, grouping);
    byKey.putIfAbsent(key, () => <AllocationHolding>[]).add(holding);
  }

  var totalMinor = 0;
  var missing = false;
  final missingKeys = <String>{};
  for (final entry in byKey.entries) {
    for (final holding in entry.value) {
      final value = holding.value;
      if (value == null) {
        missing = true;
        missingKeys.add(entry.key);
      } else {
        totalMinor += value.minor;
      }
    }
  }

  final keys = byKey.keys.toList()
    ..sort((a, b) {
      final aMissing = missingKeys.contains(a);
      final bMissing = missingKeys.contains(b);
      if (aMissing != bMissing) {
        return aMissing ? 1 : -1;
      }
      final aValue = _sumMinor(byKey[a]!);
      final bValue = _sumMinor(byKey[b]!);
      final compare = bValue.compareTo(aValue);
      return compare != 0 ? compare : a.compareTo(b);
    });

  final values = <Decimal>[
    for (final key in keys)
      if (!missingKeys.contains(key))
        Money.fromMinor(_sumMinor(byKey[key]!), mainCurrency).toDecimal(),
  ];
  // A Missing group makes the whole allocation Missing: no group keeps a
  // share of an unknown total (SPEC 4.3).
  final shares = missing || values.isEmpty
      ? const <Percent>[]
      : Percent.split(values, scale: 0);

  var shareIndex = 0;
  final groups = <AllocationGroup>[];
  for (final key in keys) {
    final members = byKey[key]!;
    final groupMissing = missingKeys.contains(key);
    groups.add(
      AllocationGroup(
        key: key,
        value: groupMissing
            ? null
            : Money.fromMinor(_sumMinor(members), mainCurrency),
        share: groupMissing || shares.isEmpty ? null : shares[shareIndex++],
        symbols: <String>[for (final holding in members) holding.symbol],
      ),
    );
  }

  return AllocationView(
    grouping: grouping,
    total: missing ? null : Money.fromMinor(totalMinor, mainCurrency),
    groups: groups,
    holdingCount: kept.length,
  );
}

String _keyOf(AllocationHolding holding, AllocationGrouping grouping) =>
    switch (grouping) {
      AllocationGrouping.assetClass => holding.assetClass,
      AllocationGrouping.market =>
        holding.market.isEmpty ? allocationCashMarket : holding.market,
      AllocationGrouping.sector =>
        holding.sector == null ? allocationSectorNotRecorded : holding.sector!,
      AllocationGrouping.currency => holding.currency,
    };

int _sumMinor(List<AllocationHolding> holdings) {
  var total = 0;
  for (final holding in holdings) {
    final value = holding.value;
    if (value != null) {
      total += value.minor;
    }
  }
  return total;
}
