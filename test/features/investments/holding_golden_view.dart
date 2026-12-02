// X44 test fixture: the Appendix A NVDA holding, in the shape of the screen.
//
// 158 shares at $197.47 is $31,200.26. The lots are the recorded acquisitions
// and the origins are their source. Synthetic data only (AGENTS 3).

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/domain/investments/holding_detail.dart';
import 'package:contour/features/investments/holding_detail_models.dart';
import 'package:decimal/decimal.dart';

const Currency holdingUsd = Currency.usd;

Money holdingMoney(int minor) => Money.fromMinor(minor, holdingUsd);

Decimal holdingDecimal(String value) => Decimal.parse(value);

HoldingLot _lot({
  required String id,
  required LocalDate date,
  required HoldingOrigin origin,
  required String shares,
  required String price,
}) =>
    HoldingLot(
      id: id,
      date: date,
      origin: origin,
      shares: holdingDecimal(shares),
      price: holdingDecimal(price),
    );

HoldingChartSeries _series(List<(String, String)> points) {
  final observations = <HoldingChartPoint>[
    for (final point in points)
      HoldingChartPoint(
        date: LocalDate.parse(point.$1),
        price: Money.fromDecimal(holdingDecimal(point.$2), holdingUsd),
      ),
  ];
  return HoldingChartSeries(points: observations);
}

HoldingDetailView holdingGoldenView() {
  final lots = <HoldingLot>[
    _lot(
      id: 'l-1',
      date: LocalDate(2024, 2, 15),
      origin: HoldingOrigin.bought,
      shares: '58',
      price: '120.00',
    ),
    _lot(
      id: 'l-2',
      date: LocalDate(2025, 8, 15),
      origin: HoldingOrigin.vest,
      shares: '20',
      price: '178.20',
    ),
    _lot(
      id: 'l-3',
      date: LocalDate(2025, 11, 30),
      origin: HoldingOrigin.purchasePlan,
      shares: '12',
      price: '150.00',
    ),
    _lot(
      id: 'l-4',
      date: LocalDate(2026, 2, 15),
      origin: HoldingOrigin.vest,
      shares: '20',
      price: '165.40',
    ),
    _lot(
      id: 'l-5',
      date: LocalDate(2026, 5, 15),
      origin: HoldingOrigin.vest,
      shares: '20',
      price: '181.90',
    ),
    _lot(
      id: 'l-6',
      date: LocalDate(2026, 8, 15),
      origin: HoldingOrigin.vest,
      shares: '28',
      price: '190.30',
    ),
  ];
  final year = <(String, String)>[
    ('2025-09-30', '171.20'),
    ('2025-10-31', '176.40'),
    ('2025-11-30', '180.10'),
    ('2025-12-31', '184.60'),
    ('2026-01-31', '186.20'),
    ('2026-02-28', '189.40'),
    ('2026-03-31', '187.10'),
    ('2026-04-30', '191.80'),
    ('2026-05-31', '194.20'),
    ('2026-06-30', '196.10'),
    ('2026-07-31', '195.30'),
    ('2026-08-14', '197.47'),
  ];
  return HoldingDetailView(
    accountId: 'a-brokerage',
    securityId: 's-nvda',
    symbol: 'NVDA',
    name: 'NVIDIA',
    exchange: 'Nasdaq',
    currency: holdingUsd,
    mainCurrency: holdingUsd,
    quantity: holdingDecimal('158'),
    price: holdingDecimal('197.47'),
    value: holdingMoney(3120026),
    todayChange: holdingMoney(34286),
    todayPercent: Percent.fromPoints(holdingDecimal('1.11')),
    yearChange: holdingMoney(4147),
    yearPercent: Percent.fromPoints(holdingDecimal('15.4')),
    invested: holdingMoney(2189880),
    unrealised: holdingMoney(930146),
    unrealisedPercent: Percent.fromPoints(holdingDecimal('42.47')),
    realisedAllTime: holdingMoney(0),
    dividends: holdingMoney(6000),
    ofInvestments: Percent.fromPoints(holdingDecimal('24.04')),
    ofNetWorth: Percent.fromPoints(holdingDecimal('17.33')),
    averageCost: holdingDecimal('138.60'),
    priceDate: LocalDate(2026, 8, 15),
    isEstimated: false,
    sector: 'Technology',
    accountName: 'Brokerage',
    lots: lots,
    origins: HoldingOrigins(
      shares: holdingDecimal('158'),
      rows: <HoldingOriginShare>[
        HoldingOriginShare(
          origin: HoldingOrigin.vest,
          shares: holdingDecimal('88'),
          share: Percent.fromPoints(holdingDecimal('56')),
        ),
        HoldingOriginShare(
          origin: HoldingOrigin.purchasePlan,
          shares: holdingDecimal('12'),
          share: Percent.fromPoints(holdingDecimal('8')),
        ),
        HoldingOriginShare(
          origin: HoldingOrigin.bought,
          shares: holdingDecimal('58'),
          share: Percent.fromPoints(holdingDecimal('36')),
        ),
      ],
    ),
    series: <HoldingPeriod, HoldingChartSeries>{
      HoldingPeriod.oneDay: _series(<(String, String)>[
        ('2026-08-14', '195.30'),
        ('2026-08-15', '197.47'),
      ]),
      HoldingPeriod.oneWeek: _series(<(String, String)>[
        ('2026-08-08', '193.80'),
        ('2026-08-15', '197.47'),
      ]),
      HoldingPeriod.oneMonth: _series(<(String, String)>[
        ('2026-07-31', '195.30'),
        ('2026-08-15', '197.47'),
      ]),
      HoldingPeriod.yearToDate: _series(year.sublist(4)),
      HoldingPeriod.oneYear: _series(year),
      HoldingPeriod.all: _series(<(String, String)>[
        ('2024-02-15', '138.60'),
        ...year,
      ]),
    },
  );
}
