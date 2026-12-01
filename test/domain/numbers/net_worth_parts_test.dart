// SPEC 4.7, NUM-001; P4-BRIDGE-RULES: the four parts from two snapshots.
import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/domain/numbers/net_worth_bridge.dart';
import 'package:contour/domain/numbers/net_worth_parts.dart';
import 'package:contour/domain/numbers/net_worth_snapshot.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

const Currency _usd = Currency.usd;
final LocalDate _date = LocalDate(2026, 10, 13);

NetWorthSnapshot _snap(List<SnapshotItem> items) =>
    NetWorthSnapshot(date: _date, mainCurrency: _usd, items: items);

SnapshotItem _cash({
  String id = 'cash',
  required int nativeMinor,
  int? mainMinor,
  String currencyCode = 'USD',
  Decimal? rateToMain,
}) =>
    SnapshotItem(
      id: id,
      name: id,
      kind: SnapshotItemKind.cash,
      currencyCode: currencyCode,
      nativeMinor: nativeMinor,
      mainMinor: mainMinor ?? nativeMinor,
      rateToMain: rateToMain,
    );

SnapshotItem _holding({
  required String quantity,
  required String price,
  required int mainMinor,
  String currencyCode = 'USD',
  Decimal? rateToMain,
}) =>
    SnapshotItem(
      id: 'holding',
      name: 'VTI',
      kind: SnapshotItemKind.investment,
      currencyCode: currencyCode,
      quantity: Decimal.parse(quantity),
      price: Decimal.parse(price),
      nativeMinor: mainMinor,
      mainMinor: mainMinor,
      rateToMain: rateToMain,
    );

Money _money(int major) => Money.fromMinor(major * 100, _usd);

void main() {
  test('cash change with an external flow is Kept', () {
    final result = calculateNetWorthParts(
      opening: _snap(<SnapshotItem>[_cash(nativeMinor: 100000)]),
      closing: _snap(<SnapshotItem>[_cash(nativeMinor: 120000)]),
      flowFor: (id) => ItemFlow(
        external: _money(200),
        transfer: Money.zero(_usd),
      ),
    );

    expect(result, isA<NetWorthPartsAvailable>());
    final parts = (result as NetWorthPartsAvailable).parts;
    expect(parts.kept.minor, 20000);
    expect(parts.markets.minor, 0);
    expect(parts.currency.minor, 0);
    expect(parts.values.minor, 0);
  });

  test('a price change is Markets, not Values', () {
    final result = calculateNetWorthParts(
      opening: _snap(<SnapshotItem>[
        _holding(quantity: '10', price: '100', mainMinor: 100000),
      ]),
      closing: _snap(<SnapshotItem>[
        _holding(quantity: '10', price: '120', mainMinor: 120000),
      ]),
      flowFor: (id) => ItemFlow(
        external: Money.zero(_usd),
        transfer: Money.zero(_usd),
      ),
    );

    final parts = (result as NetWorthPartsAvailable).parts;
    expect(parts.markets.minor, 20000);
    expect(parts.currency.minor, 0);
    expect(parts.values.minor, 0);
  });

  test('a rate change on an unchanged foreign balance is Currency', () {
    final result = calculateNetWorthParts(
      opening: _snap(<SnapshotItem>[
        _cash(
          nativeMinor: 50000,
          mainMinor: 50000,
          currencyCode: 'EUR',
          rateToMain: Decimal.one,
        ),
      ]),
      closing: _snap(<SnapshotItem>[
        _cash(
          nativeMinor: 50000,
          mainMinor: 55000,
          currencyCode: 'EUR',
          rateToMain: Decimal.parse('1.1'),
        ),
      ]),
      flowFor: (id) => ItemFlow(
        external: Money.zero(_usd),
        transfer: Money.zero(_usd),
      ),
    );

    final parts = (result as NetWorthPartsAvailable).parts;
    expect(parts.currency.minor, 5000);
    expect(parts.markets.minor, 0);
    expect(parts.values.minor, 0);
  });

  test('the bridge from the parts adds up', () {
    final opening = _snap(<SnapshotItem>[
      _cash(nativeMinor: 100000),
      _holding(quantity: '10', price: '100', mainMinor: 100000),
    ]);
    final closing = _snap(<SnapshotItem>[
      _cash(nativeMinor: 120000),
      _holding(quantity: '10', price: '120', mainMinor: 120000),
    ]);
    final result = calculateNetWorthParts(
      opening: opening,
      closing: closing,
      flowFor: (id) => ItemFlow(
        external: id == 'cash' ? _money(200) : Money.zero(_usd),
        transfer: Money.zero(_usd),
      ),
    );
    final parts = (result as NetWorthPartsAvailable).parts;

    expect(parts.kept.minor, 20000);
    expect(parts.markets.minor, 20000);
    expect(parts.values.minor, 0);
    final bridge = bridgeFromParts(
      opening: opening,
      closing: closing,
      parts: parts,
    );
    expect(bridge, isA<NetWorthBridgeAvailable>());
  });

  test('a quantity change without dated flows makes Markets Missing', () {
    final result = calculateNetWorthParts(
      opening: _snap(<SnapshotItem>[
        _holding(quantity: '10', price: '100', mainMinor: 100000),
      ]),
      closing: _snap(<SnapshotItem>[
        _holding(quantity: '12', price: '100', mainMinor: 120000),
      ]),
      flowFor: (id) => ItemFlow(
        external: Money.zero(_usd),
        transfer: Money.zero(_usd),
      ),
    );

    expect(result, isA<NetWorthPartsIsMissing>());
    expect(
      (result as NetWorthPartsIsMissing).reason,
      NetWorthPartsMissing.markets,
    );
  });

  test('a change with no flow makes Values Missing, never a number', () {
    final result = calculateNetWorthParts(
      opening: _snap(<SnapshotItem>[_cash(nativeMinor: 100000)]),
      closing: _snap(<SnapshotItem>[_cash(nativeMinor: 120000)]),
      flowFor: (id) => null,
    );

    expect(result, isA<NetWorthPartsIsMissing>());
    expect(
      (result as NetWorthPartsIsMissing).reason,
      NetWorthPartsMissing.valuesPart,
    );
  });

  test('an item present on one side only needs its dated flow', () {
    final result = calculateNetWorthParts(
      opening: _snap(<SnapshotItem>[_cash(nativeMinor: 100000)]),
      closing: _snap(<SnapshotItem>[
        _cash(nativeMinor: 100000),
        _holding(quantity: '1', price: '100', mainMinor: 10000),
      ]),
      flowFor: (id) => ItemFlow(
        external: Money.zero(_usd),
        transfer: Money.zero(_usd),
      ),
    );

    expect(result, isA<NetWorthPartsIsMissing>());
    expect(
      (result as NetWorthPartsIsMissing).reason,
      NetWorthPartsMissing.scope,
    );
  });

  test('prepareNetWorthBridge returns the bridge when the parts add up', () {
    final opening = _snap(<SnapshotItem>[
      _cash(nativeMinor: 100000),
    ]);
    final closing = _snap(<SnapshotItem>[
      _cash(nativeMinor: 120000),
    ]);
    final result = prepareNetWorthBridge(
      opening: opening,
      closing: closing,
      flows: <String, ItemFlow>{
        'cash': ItemFlow(external: _money(200), transfer: Money.zero(_usd)),
      },
    );
    expect(result, isA<NetWorthBridgeAvailable>());
    final bridge = (result as NetWorthBridgeAvailable).bridge;
    expect(bridge.kept.minor, 20000);
    expect(bridge.change.minor, 20000);
    expect(bridge.addsUp, isTrue);
  });

  test('a scope gap maps to a Missing Markets part', () {
    final result = prepareNetWorthBridge(
      opening: _snap(<SnapshotItem>[_cash(nativeMinor: 100000)]),
      closing: _snap(<SnapshotItem>[
        _cash(nativeMinor: 100000),
        _holding(quantity: '1', price: '100', mainMinor: 10000),
      ]),
      flows: const <String, ItemFlow>{},
    );
    expect(result, isA<NetWorthBridgeIsMissing>());
    expect(
      (result as NetWorthBridgeIsMissing).reason,
      NetWorthBridgeMissing.markets,
    );
  });
}
