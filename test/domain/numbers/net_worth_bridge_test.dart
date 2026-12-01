// SPEC 4.7, NUM-001: the four-part net worth bridge.
import 'package:contour/core/money.dart';
import 'package:contour/domain/numbers/net_worth_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;

Money _money(int major) => Money.fromMinor(major * 100, _usd);

NetWorthBridgeResult _bridge({
  int opening = 182332,
  int closing = 187822,
  int kept = 4260,
  int markets = 1780,
  int currency = -550,
  int values = 0,
  int? missingMarkets,
}) {
  return buildNetWorthBridge(
    opening: _money(opening),
    closing: _money(closing),
    kept: _money(kept),
    markets: missingMarkets == null ? _money(markets) : null,
    currency: _money(currency),
    values: _money(values),
  );
}

void main() {
  test('the Appendix A parts add up to the change', () {
    final result = _bridge();
    expect(result, isA<NetWorthBridgeAvailable>());
    final bridge = (result as NetWorthBridgeAvailable).bridge;
    expect(bridge.change.minor, 549000);
    expect(bridge.partsTotal.minor, 549000);
    expect(bridge.addsUp, isTrue);
    expect(bridge.changeShare!.value.toStringAsFixed(1), '3.0');
  });

  test('an absent part is Missing, never zero', () {
    final result = _bridge(missingMarkets: 0);
    expect(result, isA<NetWorthBridgeIsMissing>());
    expect(
      (result as NetWorthBridgeIsMissing).reason,
      NetWorthBridgeMissing.markets,
    );
  });

  test('explicit Values zero is a real part', () {
    final result = _bridge(values: 0);
    expect(result, isA<NetWorthBridgeAvailable>());
  });

  test('parts that do not add up are Not available, with no residual', () {
    final result = _bridge(markets: 1700);
    expect(result, isA<NetWorthBridgeNotBalanced>());
    expect((result as NetWorthBridgeNotBalanced).difference.minor, 8000);
  });

  test('a zero opening keeps the bridge but has no share', () {
    final result = _bridge(opening: 0, closing: 5490);
    expect(result, isA<NetWorthBridgeAvailable>());
    expect((result as NetWorthBridgeAvailable).bridge.changeShare, isNull);
  });

  test('the bridge uses one currency', () {
    expect(
      () => NetWorthBridge(
        opening: Money.fromMinor(1000, _usd),
        closing: Money.fromMinor(2000, _usd),
        kept: Money.fromMinor(1000, Currency('EUR', minorUnits: 2)),
        markets: Money.fromMinor(0, _usd),
        currency: Money.fromMinor(0, _usd),
        values: Money.fromMinor(0, _usd),
      ),
      throwsArgumentError,
    );
  });
}
