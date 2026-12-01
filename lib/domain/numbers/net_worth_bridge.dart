// SPEC 4.7, NUM-001; SCREENS X40b: the four-part net worth bridge.
//
// Net worth, this month = You kept (money in - money out) + Markets (price
// changes of investments and market-priced assets) + Currency (exchange-rate
// effect on items in other currencies) + Values (new real values,
// depreciation, interest, contributions to valued assets, if not zero).
//
// The parts add up to the total change. A part with no source data is Missing,
// never zero. An unexplained difference is never put into Values (NUM-001): a
// bridge that does not add up is Not available.
library;

import '../../core/money.dart';
import '../../core/percent.dart';
import 'spending_ratio.dart';

/// The part whose source data is absent.
enum NetWorthBridgeMissing {
  opening,
  closing,
  kept,
  markets,
  currency,
  valuesPart,
}

/// The four parts of one period and the two net worth values.
final class NetWorthBridge {
  NetWorthBridge({
    required this.opening,
    required this.closing,
    required this.kept,
    required this.markets,
    required this.currency,
    required this.values,
  }) {
    final code = opening.currency.code;
    for (final part in <Money>[closing, kept, markets, currency, values]) {
      if (part.currency.code != code) {
        throw ArgumentError('The bridge uses one currency');
      }
    }
  }

  final Money opening;
  final Money closing;
  final Money kept;
  final Money markets;
  final Money currency;
  final Money values;

  /// The total change from opening to closing.
  Money get change => closing - opening;

  /// The sum of the four parts.
  Money get partsTotal => kept + markets + currency + values;

  /// NUM-001: the parts must equal the change. No residual is ever added.
  bool get addsUp => partsTotal.minor == change.minor;

  /// The change as a share of the opening value, or null when it is zero.
  Percent? get changeShare => percentOfMoney(change, opening);
}

/// One bridge result.
sealed class NetWorthBridgeResult {
  const NetWorthBridgeResult();
}

/// The parts are present and add up.
final class NetWorthBridgeAvailable extends NetWorthBridgeResult {
  const NetWorthBridgeAvailable(this.bridge);

  final NetWorthBridge bridge;
}

/// A source part is absent. The attribution stays Missing (SPEC 4.7).
final class NetWorthBridgeIsMissing extends NetWorthBridgeResult {
  const NetWorthBridgeIsMissing(this.reason);

  final NetWorthBridgeMissing reason;
}

/// The parts do not add up. It is not shown and never filled with a residual.
final class NetWorthBridgeNotBalanced extends NetWorthBridgeResult {
  const NetWorthBridgeNotBalanced(this.difference);

  final Money difference;
}

/// Builds the bridge, or its factual state.
///
/// A null part is Missing, never zero. `Values` may be an explicit zero; that
/// is not the same as absent.
NetWorthBridgeResult buildNetWorthBridge({
  required Money? opening,
  required Money? closing,
  required Money? kept,
  required Money? markets,
  required Money? currency,
  required Money? values,
}) {
  if (opening == null) {
    return const NetWorthBridgeIsMissing(NetWorthBridgeMissing.opening);
  }
  if (closing == null) {
    return const NetWorthBridgeIsMissing(NetWorthBridgeMissing.closing);
  }
  if (kept == null) {
    return const NetWorthBridgeIsMissing(NetWorthBridgeMissing.kept);
  }
  if (markets == null) {
    return const NetWorthBridgeIsMissing(NetWorthBridgeMissing.markets);
  }
  if (currency == null) {
    return const NetWorthBridgeIsMissing(NetWorthBridgeMissing.currency);
  }
  if (values == null) {
    return const NetWorthBridgeIsMissing(NetWorthBridgeMissing.valuesPart);
  }
  final bridge = NetWorthBridge(
    opening: opening,
    closing: closing,
    kept: kept,
    markets: markets,
    currency: currency,
    values: values,
  );
  if (!bridge.addsUp) {
    return NetWorthBridgeNotBalanced(bridge.change - bridge.partsTotal);
  }
  return NetWorthBridgeAvailable(bridge);
}
