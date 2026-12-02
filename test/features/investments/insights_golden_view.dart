// X43h test fixture: the Appendix A insights, in the shape of the screen.
//
// NVDA +1.1% and JPM −0.4% today; NVDA is 24% of the investments; the
// currency effect is −$694; $500 a month goes to VTI. Synthetic data only
// (AGENTS 3).

import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/domain/investments/allocation.dart';
import 'package:contour/features/investments/insights_models.dart';
import 'package:decimal/decimal.dart';

const Currency insightsUsd = Currency.usd;

Money insightsMoney(int minor) => Money.fromMinor(minor, insightsUsd);

Percent insightsPoints(String value) =>
    Percent.fromPoints(Decimal.parse(value));

AllocationGroup _group(String code, int minor, String share) => AllocationGroup(
      key: code,
      value: insightsMoney(minor),
      share: insightsPoints(share),
      symbols: <String>[code],
    );

InsightsView insightsGoldenView() => InsightsView(
      currency: insightsUsd,
      year: 2026,
      movers: <InsightMover>[
        InsightMover(symbol: 'NVDA', todayPercent: insightsPoints('1.1')),
        InsightMover(symbol: 'JPM', todayPercent: insightsPoints('-0.4')),
      ],
      largestSymbol: 'NVDA',
      largestShare: insightsPoints('24'),
      currencies: <AllocationGroup>[
        _group('USD', 10760000, '83'),
        _group('INR', 1260000, '10'),
        _group('TWD', 960000, '7'),
      ],
      currencyEffect: insightsMoney(-69400),
      effectCurrencies: <String>['INR', 'TWD'],
      monthlyAdded: insightsMoney(50000),
      monthlyNames: <String>['VTI'],
      lots: 24,
      lotsOverOneYear: 18,
      feesThisYear: insightsMoney(6400),
      splitsThisYear: 1,
    );
