// X43e test fixture: the Appendix A gains, in the shape of the screen.
//
// Value $129,800, invested $98,200, unrealised $31,600 (+32.2%). Realised
// +$2,140 in 2026 (all time +$6,880), dividends $410, fees $64. Synthetic
// data only (AGENTS 3).

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/features/investments/gains_models.dart';
import 'package:decimal/decimal.dart';

const Currency gainsUsd = Currency.usd;

Money gainsMoney(int minor) => Money.fromMinor(minor, gainsUsd);

Percent gainsPoints(String value) => Percent.fromPoints(Decimal.parse(value));

HoldingGain _holding(String symbol, String name, int gainMinor) => HoldingGain(
      symbol: symbol,
      name: name,
      value: null,
      invested: null,
      gain: gainsMoney(gainMinor),
    );

GainsView gainsGoldenView() {
  final holdings = <HoldingGain>[
    _holding('VTI', 'Vanguard Total Stock Market ETF', 1100000),
    _holding('NVDA', 'NVIDIA Corporation', 930000),
    _holding('Flexi Cap Fund', 'Flexi Cap Fund, direct', 320000),
    _holding('AAPL', 'Apple Inc.', 310000),
    _holding('0050', 'Yuanta Taiwan 50', 210000),
    _holding('TSMC', 'Taiwan Semiconductor', 100000),
    _holding('Nifty 50', 'Nifty 50 ETF', 80000),
    _holding('JPM', 'JPMorgan Chase', 80000),
    _holding('GLD', 'SPDR Gold Shares', 70000),
    _holding('JNJ', 'Johnson & Johnson', 20000),
    _holding('BND', 'Vanguard Total Bond Market ETF', -60000),
  ];
  return GainsView(
    currency: gainsUsd,
    year: 2026,
    value: gainsMoney(12980000),
    invested: gainsMoney(9820000),
    unrealised: gainsMoney(3160000),
    unrealisedPercent: gainsPoints('32.2'),
    realisedThisYear: gainsMoney(214000),
    realisedAllTime: gainsMoney(688000),
    dividendsThisYear: gainsMoney(41000),
    dividendsAllTime: gainsMoney(195000),
    feesThisYear: gainsMoney(6400),
    feesAllTime: gainsMoney(6400),
    holdings: holdings,
    salesThisYear: <SaleView>[
      SaleView(
        symbol: 'AAPL',
        date: LocalDate(2026, 3, 14),
        quantity: Decimal.fromInt(20),
        gain: gainsMoney(161000),
      ),
      SaleView(
        symbol: 'VXUS',
        date: LocalDate(2026, 6, 22),
        quantity: Decimal.fromInt(100),
        gain: gainsMoney(53000),
      ),
    ],
    salesAllTime: <SaleView>[
      SaleView(
        symbol: 'AAPL',
        date: LocalDate(2026, 3, 14),
        quantity: Decimal.fromInt(20),
        gain: gainsMoney(161000),
      ),
      SaleView(
        symbol: 'VXUS',
        date: LocalDate(2026, 6, 22),
        quantity: Decimal.fromInt(100),
        gain: gainsMoney(53000),
      ),
      SaleView(
        symbol: 'BND',
        date: LocalDate(2024, 11, 2),
        quantity: Decimal.fromInt(50),
        gain: gainsMoney(24000),
      ),
    ],
    lots: 24,
    lotsOverOneYear: 18,
    cash: gainsMoney(600000),
  );
}

GainsView gainsMissingView() => const GainsView(
      currency: gainsUsd,
      year: 2026,
      value: null,
      invested: null,
      unrealised: null,
      unrealisedPercent: null,
      realisedThisYear: null,
      realisedAllTime: null,
      dividendsThisYear: null,
      dividendsAllTime: null,
      feesThisYear: null,
      feesAllTime: null,
      holdings: <HoldingGain>[],
      salesThisYear: <SaleView>[],
      salesAllTime: <SaleView>[],
      lots: 0,
      lotsOverOneYear: 0,
      cash: null,
    );
