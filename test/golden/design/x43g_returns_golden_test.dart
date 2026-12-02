@Tags(<String>['golden'])
library;

import 'package:contour/core/dates.dart';
import 'package:contour/core/money.dart';
import 'package:contour/core/percent.dart';
import 'package:contour/design/design.dart';
import 'package:contour/domain/returns/returns.dart';
import 'package:contour/features/investments/returns_models.dart';
import 'package:contour/features/investments/x43g_returns.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';

const Currency _usd = Currency.usd;

Percent _points(String value) => Percent.fromPoints(Decimal.parse(value));

ReturnsResult _result({
  String? money,
  String? annual,
  String? total,
  bool xirr = true,
}) {
  return ReturnsResult(
    start: LocalDate(2025, 1, 1),
    end: LocalDate(2026, 1, 1),
    currency: _usd,
    days: xirr ? 365 : 30,
    cumulativeTwr: total == null
        ? const MissingReturn(ReturnMissingReason.openingValue)
        : AvailableReturn(_points(total)),
    annualisedTwr: annual == null
        ? const NotAvailableReturn(ReturnNotAvailableReason.periodUnderOneYear)
        : AvailableReturn(_points(annual)),
    moneyWeighted: money == null
        ? const MissingReturn(ReturnMissingReason.openingValue)
        : AvailableReturn(_points(money)),
    moneyWeightedBasis:
        xirr ? MoneyWeightedBasis.xirr : MoneyWeightedBasis.periodReturn,
  );
}

ReturnsView _view() => ReturnsView(
      currency: _usd,
      rows: <ReturnsRow>[
        ReturnsRow(
          period: ReturnsPeriod.oneMonth,
          result: _result(money: '4.1', total: '4.7', xirr: false),
        ),
        ReturnsRow(
          period: ReturnsPeriod.oneYear,
          result: _result(money: '16.9', annual: '18.6', total: '18.6'),
        ),
        ReturnsRow(
          period: ReturnsPeriod.threeYears,
          result: _result(money: '11.2', annual: '11.8', total: '39.8'),
        ),
        const ReturnsRow(period: ReturnsPeriod.fiveYears),
        const ReturnsRow(period: ReturnsPeriod.all),
      ],
    );

void main() {
  for (final theme in <(String, ThemeData)>[
    ('dark', AppTheme.dark()),
    ('light', AppTheme.light()),
  ]) {
    for (final scale in goldenScales) {
      testWidgets('returns ${theme.$1} ${scale}x', (tester) async {
        await loadContourFonts();
        await tester.binding.setSurfaceSize(
          Size(420, scale == 1.0 ? 1500 : 2300),
        );
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          goldenApp(
            theme: theme.$2,
            section: Section.wealth,
            textScale: scale,
            child: X43gReturns(
              gateway: const UnavailableReturnsGateway(),
              view: _view(),
              onBack: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
            'screens_x43g_returns_${theme.$1}_${scale}x.png',
          ),
        );
      });
    }
  }
}
