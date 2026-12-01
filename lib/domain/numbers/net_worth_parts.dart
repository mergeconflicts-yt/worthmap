// SPEC 4.7, NUM-001; DECISIONS `P4-BRIDGE-RULES`: the four parts from two
// net worth snapshots.
//
// Opening and closing use the same cut-offs. Each part comes from its own
// source; a quantity or native value that changed inside the period needs its
// dated flow, or the part is Missing. An unexplained difference never becomes
// Values.
library;

import 'package:decimal/decimal.dart';

import '../../core/money.dart';
import '../../core/percent.dart';
import '../numbers/spending_ratio.dart';
import 'net_worth_bridge.dart';
import 'net_worth_snapshot.dart';

/// The flows of one item inside the period, in the main currency.
final class ItemFlow {
  const ItemFlow({required this.external, required this.transfer});

  /// Money in (+) or out (-) from outside the person's own items.
  final Money external;

  /// Money in (+) or out (-) from another own item. Transfers net to zero.
  final Money transfer;
}

/// The four parts, all in one currency.
final class NetWorthParts {
  const NetWorthParts({
    required this.kept,
    required this.markets,
    required this.currency,
    required this.values,
  });

  final Money kept;
  final Money markets;
  final Money currency;
  final Money values;
}

/// Why a part is Missing.
enum NetWorthPartsMissing {
  kept,
  markets,
  currency,
  valuesPart,
  scope,
}

/// The parts or their factual state.
sealed class NetWorthPartsResult {
  const NetWorthPartsResult();
}

final class NetWorthPartsAvailable extends NetWorthPartsResult {
  const NetWorthPartsAvailable(this.parts);

  final NetWorthParts parts;
}

final class NetWorthPartsIsMissing extends NetWorthPartsResult {
  const NetWorthPartsIsMissing(this.reason);

  final NetWorthPartsMissing reason;
}

/// Calculates the parts from [opening] and [closing] and the per-item flows.
///
/// A null [flowFor] result for an item that changed makes Values Missing: the
/// change has no source. An investment whose quantity changed makes Markets
/// Missing. A foreign item whose native value changed makes Currency Missing.
NetWorthPartsResult calculateNetWorthParts({
  required NetWorthSnapshot opening,
  required NetWorthSnapshot closing,
  required ItemFlow? Function(String id) flowFor,
}) {
  if (opening.mainCurrency != closing.mainCurrency) {
    return const NetWorthPartsIsMissing(NetWorthPartsMissing.valuesPart);
  }
  final currency = opening.mainCurrency;
  final openingById = <String, SnapshotItem>{
    for (final item in opening.items) item.id: item,
  };
  final closingById = <String, SnapshotItem>{
    for (final item in closing.items) item.id: item,
  };
  if (openingById.keys.any((id) => !closingById.containsKey(id)) ||
      closingById.keys.any((id) => !openingById.containsKey(id))) {
    // A bought or sold item needs its dated flow to split flow from price.
    return const NetWorthPartsIsMissing(NetWorthPartsMissing.scope);
  }

  var kept = Money.zero(currency);
  var markets = Money.zero(currency);
  var currencyEffect = Money.zero(currency);
  var values = Money.zero(currency);

  for (final id in openingById.keys) {
    final before = openingById[id]!;
    final after = closingById[id]!;
    final open = before.mainMinor;
    final close = after.mainMinor;
    if (open == null || close == null) {
      return const NetWorthPartsIsMissing(NetWorthPartsMissing.scope);
    }
    final flow = flowFor(id);
    if (flow != null) {
      kept = kept + flow.external;
    }

    var marketsItem = Money.zero(currency);
    var currencyItem = Money.zero(currency);
    if (before.kind == SnapshotItemKind.investment) {
      final split = _investmentSplit(before, after, currency);
      if (split == null) {
        return const NetWorthPartsIsMissing(NetWorthPartsMissing.markets);
      }
      marketsItem = split.markets;
      currencyItem = split.currency;
    } else if (before.currencyCode != currency.code ||
        after.currencyCode != currency.code) {
      if (before.nativeMinor != after.nativeMinor) {
        return const NetWorthPartsIsMissing(NetWorthPartsMissing.currency);
      }
      final rateOpen = before.rateToMain;
      final rateClose = after.rateToMain;
      if (rateOpen == null || rateClose == null) {
        return const NetWorthPartsIsMissing(NetWorthPartsMissing.currency);
      }
      currencyItem = Money.fromDecimal(
        Money.fromMinor(
              before.nativeMinor!,
              Currency.of(before.currencyCode),
            ).toDecimal() *
            (rateClose - rateOpen),
        currency,
      );
    }

    final change =
        Money.fromMinor(close, currency) - Money.fromMinor(open, currency);
    if (flow == null) {
      if (change.minor != 0) {
        return const NetWorthPartsIsMissing(NetWorthPartsMissing.valuesPart);
      }
      continue;
    }
    markets = markets + marketsItem;
    currencyEffect = currencyEffect + currencyItem;
    values = values +
        (change - flow.external - flow.transfer - marketsItem - currencyItem);
  }

  return NetWorthPartsAvailable(
    NetWorthParts(
      kept: kept,
      markets: markets,
      currency: currencyEffect,
      values: values,
    ),
  );
}

final class _Split {
  const _Split({required this.markets, required this.currency});

  final Money markets;
  final Money currency;
}

_Split? _investmentSplit(
  SnapshotItem before,
  SnapshotItem after,
  Currency main,
) {
  final quantity = before.quantity;
  final quantityAfter = after.quantity;
  final priceOpen = before.price;
  final priceClose = after.price;
  if (quantity == null ||
      quantityAfter == null ||
      priceOpen == null ||
      priceClose == null ||
      quantity != quantityAfter) {
    return null;
  }
  final rateOpen =
      before.currencyCode == main.code ? Decimal.one : before.rateToMain;
  final rateClose =
      after.currencyCode == main.code ? Decimal.one : after.rateToMain;
  if (rateOpen == null || rateClose == null) {
    return null;
  }
  final markets = Money.fromDecimal(
    quantity * (priceClose - priceOpen) * rateClose,
    main,
  );
  final currency = Money.fromDecimal(
    quantity * priceOpen * (rateClose - rateOpen),
    main,
  );
  return _Split(markets: markets, currency: currency);
}

/// The bridge from the parts and the two net worth values.
NetWorthBridgeResult bridgeFromParts({
  required NetWorthSnapshot opening,
  required NetWorthSnapshot closing,
  required NetWorthParts parts,
}) {
  final currency = opening.mainCurrency;
  return buildNetWorthBridge(
    opening: opening.totalMinor == null
        ? null
        : Money.fromMinor(opening.totalMinor!, currency),
    closing: closing.totalMinor == null
        ? null
        : Money.fromMinor(closing.totalMinor!, currency),
    kept: parts.kept,
    markets: parts.markets,
    currency: parts.currency,
    values: parts.values,
  );
}

/// The bridge from two snapshots and the per-item flows.
NetWorthBridgeResult prepareNetWorthBridge({
  required NetWorthSnapshot opening,
  required NetWorthSnapshot closing,
  required Map<String, ItemFlow> flows,
}) {
  final parts = calculateNetWorthParts(
    opening: opening,
    closing: closing,
    flowFor: (id) => flows[id],
  );
  if (parts is NetWorthPartsIsMissing) {
    return NetWorthBridgeIsMissing(
      switch (parts.reason) {
        NetWorthPartsMissing.kept => NetWorthBridgeMissing.kept,
        NetWorthPartsMissing.markets ||
        NetWorthPartsMissing.scope =>
          NetWorthBridgeMissing.markets,
        NetWorthPartsMissing.currency => NetWorthBridgeMissing.currency,
        NetWorthPartsMissing.valuesPart => NetWorthBridgeMissing.valuesPart,
      },
    );
  }
  return bridgeFromParts(
    opening: opening,
    closing: closing,
    parts: (parts as NetWorthPartsAvailable).parts,
  );
}

/// The change as a share of the opening net worth, for the card.
Percent? bridgeShare(NetWorthSnapshot opening, NetWorthSnapshot closing) {
  if (opening.totalMinor == null || closing.totalMinor == null) {
    return null;
  }
  final currency = opening.mainCurrency;
  return percentOfMoney(
    Money.fromMinor(closing.totalMinor! - opening.totalMinor!, currency),
    Money.fromMinor(opening.totalMinor!, currency),
  );
}
